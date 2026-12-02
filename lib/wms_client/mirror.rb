require 'json'
require 'logger'
require 'securerandom'
require 'time'
require 'timeout'

module WmsClient
  # Sends each Plenty call to the WMS as well, through Temporal, so a call the WMS can't take now (it is down, or a
  # call that should come before this one hasn't arrived yet) is tried again until it can. See the README,
  # "Mirroring Plenty calls through Temporal".
  #
  # The calls for one variation, from every app, go through one workflow (SequenceWorkflow) and run strictly one after
  # another, in the order they were started: a correction sets an absolute quantity, so two that swap places leave the
  # wrong one.
  #
  # Needs the temporalio gem (Ruby >= 3.3), which the app adds itself, and loads it only when it needs it: configure
  # and a disabled start load nothing of it, start loads its client, and only run_worker the worker and the workflow.
  module Mirror
    # Raised to on_error for a call start didn't hand to Temporal because Temporal failed moments ago.
    class Unavailable < StandardError; end

    # The ways a call can fail in the WMS (Temporal application errors), and how calls are tried.
    autoload :Error,            'wms_client/mirror/errors'
    autoload :StockTooSmall,    'wms_client/mirror/errors'
    autoload :Rejected,         'wms_client/mirror/errors'
    autoload :Expired,          'wms_client/mirror/errors'
    autoload :CALL_OPTIONS,     'wms_client/mirror/sequence_workflow'
    autoload :REPORT_OPTIONS,   'wms_client/mirror/sequence_workflow'
    autoload :SequenceWorkflow, 'wms_client/mirror/sequence_workflow'
    autoload :CallActivity,     'wms_client/mirror/call_activity'
    autoload :ReportActivity,   'wms_client/mirror/report_activity'

    # SequenceWorkflow's type: start names it, so an app that only starts never loads the workflow.
    WORKFLOW = 'WmsMirrorSequence'.freeze
    # One task queue and one sequence per variation for every app: environments are Temporal namespaces of their own.
    TASK_QUEUE = 'wms-mirror'.freeze
    SEQUENCE_PREFIX = 'wms-mirror'.freeze

    # A sequence completes when no call came for this long, and continues as new after this many calls, to keep its
    # history short.
    IDLE = 10 * 60
    CALLS_PER_RUN = 200

    # The longest start waits for Temporal, since it runs inline in web requests and jobs.
    START_TIMEOUT = 3
    # How long start skips Temporal after it failed, so a request with several stock writes doesn't wait for each.
    BREAKER_SECONDS = 30

    SHUTDOWN_SIGNALS = %w[SIGINT SIGTERM].freeze
    # The longest the worker waits between two tries to reach Temporal.
    MAX_CONNECT_DELAY = 60
    # How often the disabled worker wakes up while it waits for a shutdown signal: a thread that waits for good, with
    # no other thread alive, is a deadlock to Ruby (a trap handler is no thread), and the process aborts.
    IDLE_WAKE_UP = 60

    # The answers of the WMS (and Plenty) that a later attempt can get past; any other 4xx refuses the call for good.
    RETRYABLE_STATUSES = [401, 408, 429].freeze
    # The WMS refuses a move off a location that holds too little with a 500 and Plenty's words:
    # "Quantity too small for redistribution. Enter quantity above 0." (the location is empty) or
    # "Quantity too small on warehouse location." (it holds less than the move takes).
    SHORTAGE = /quantity too small/i

    # The writes start_http mirrors, and where a path names a variation.
    VERBS = %w[post put patch delete].freeze
    VARIATION_PATH = %r{/items/\d+/variations/(\d+)(?:/|\z)}

    # What a sequence's memo shows of the call it is on.
    MEMO_KEYS = %w[endpoint method verb path source booked_at].freeze

    ENABLED = %w[true 1 yes on].freeze

    CLIENT_LOCK = Mutex.new
    RUNTIME_LOCK = Mutex.new
    # The client and runtime a forked process inherited: kept, so the garbage collector never tears down a Temporal
    # runtime whose threads only exist in the parent.
    INHERITED = [] # rubocop:disable Style/MutableConstant

    class << self
      attr_reader :address, :namespace, :task_queue, :source, :on_error, :breaker_seconds
      attr_writer :logger

      # Settings only: it loads nothing of Temporal and never connects. start connects on first use, in each process.
      #
      # source: the app's name ('buddy', 'storage', 'packing'), sent with each of its calls as X-Mirror-Source.
      def configure(enabled:, address:, namespace:, source:, task_queue: TASK_QUEUE, on_error: nil, logger: nil,
                    breaker_seconds: BREAKER_SECONDS)
        CLIENT_LOCK.synchronize do
          @enabled = ENABLED.include?(enabled.to_s.strip.downcase)
          @address = address
          @namespace = namespace
          @source = source.to_s
          @task_queue = task_queue
          @on_error = on_error
          @logger = logger if logger
          @breaker_seconds = breaker_seconds
          @breaker_until = nil
          @client = nil
        end
      end

      def enabled?
        @enabled == true
      end

      def logger
        @logger ||= Logger.new($stderr)
      end

      # Mirrors a call the app just made to Plenty (and Plenty accepted): the same endpoint, method and arguments.
      #
      #   WmsClient::Mirror.start(PlentyClient::Item::Variation::Stock, :update_redistributions,
      #                           item_id, variation_id, body)
      #
      # The calls of one variation run in the order they were started, from whichever app, in the workflow this
      # returns the id of ("wms-mirror-variation-<id>"); `sequence:` names another one ("wms-mirror-<sequence>").
      # Pass the body as a Hash (a variable or in braces), as Plenty got it.
      #
      # Returns nil when the mirror is disabled. Never raises: a call it can't hand to Temporal (also without the
      # temporalio gem) goes to on_error and the log.
      def start(endpoint, method, *args, sequence: nil, **body)
        booked_at = Time.now.utc.iso8601(3)
        args << body unless body.empty?
        return unless enabled?

        call = call_for(endpoint, method, args, booked_at)
        queue(sequence || sequence_for(call), call)
      rescue StandardError, LoadError => e
        failed(e, call || { 'endpoint' => endpoint.to_s, 'method' => method.to_s, 'args' => args, 'source' => source,
                            'booked_at' => booked_at })
        nil
      end

      # Mirrors a raw call to Plenty's REST API, such as one the phone app made: its verb, its path (with or without
      # the leading /rest) and its body, under its own key and the moment it was booked (a Time or an ISO 8601
      # string). It shares start's sequences, so both kinds keep one order per variation. Returns and fails like start.
      def start_http(verb, path, body, source:, booked_at:, key:)
        return unless enabled?

        call = http_call(verb, path, body, source:, booked_at:, key:)
        queue(sequence_for(call), call)
      rescue StandardError, LoadError => e
        failed(e, call || { 'verb' => verb.to_s, 'path' => path.to_s, 'body' => body, 'source' => source.to_s,
                            'booked_at' => booked_at.to_s, 'key' => key.to_s })
        nil
      end

      # Runs the worker of the task queue until SIGINT or SIGTERM (only buddy-wms runs it). Disabled, it only waits
      # for them, so the worker's deployment can exist where Temporal doesn't (yet); while Temporal can't be reached,
      # it keeps trying.
      def run_worker
        require 'temporalio/client'
        require 'temporalio/worker'
        stop = Queue.new
        traps = SHUTDOWN_SIGNALS.to_h { |signal| [signal, Signal.trap(signal) { stop << signal }] }
        worker_client = enabled? ? connect(stop) : idle(stop)
        traps.each { |signal, handler| Signal.trap(signal, handler) }
        return unless worker_client

        Temporalio::Worker.new(
          client: worker_client, task_queue:, logger:,
          workflows: [SequenceWorkflow], activities: [CallActivity, ReportActivity]
        ).run(shutdown_signals: SHUTDOWN_SIGNALS)
      end

      # The WmsClient module of an endpoint: a PlentyClient or WmsClient module, or its name without the namespace.
      def endpoint_name(endpoint)
        endpoint.to_s.sub(/\A(?:::)?(?:PlentyClient|WmsClient)::/, '')
      end

      # The WmsClient endpoint module of a call, refusing anything but one of its routes.
      def resolve(name, method)
        endpoint = name.split('::').reduce(WmsClient) { |scope, const| scope.const_get(const, false) }
        # An endpoint's own methods only: not Request's verbs, Config's setters or Module's methods.
        route = endpoint.is_a?(WmsClient::Request::ClassMethods) &&
                endpoint.singleton_methods(false).include?(method.to_sym)
        raise ArgumentError, "WmsClient::#{name}.#{method} is no call to the WMS" unless route

        endpoint
      end

      # Makes a call to the WMS (in CallActivity, inside its headers).
      def perform(call)
        return http.request(call['verb'], call['path'], call['body']) if call.key?('path')

        resolve(call['endpoint'], call['method']).public_send(call['method'], *call['args'])
      end

      # What the activity raises for an error the WMS answered with.
      def refusal(error)
        return StockTooSmall.new(error.message) if error.message.match?(SHORTAGE)

        status = error.message[/HTTP status: (\d+)/, 1].to_i
        # A token the WMS no longer knows: log in again on the next attempt.
        WmsClient::Config.access_token = nil if status == 401
        return error if error.is_a?(WmsClient::ServerError) || RETRYABLE_STATUSES.include?(status)

        Rejected.new(error.message)
      end

      # A failed call, as SequenceWorkflow keeps it, from the activity error that ended it: Rejected, or Expired when
      # schedule_to_close_timeout ran out (the error's cause is then the last attempt's error, or a timeout).
      def failure(call, error, failed_at)
        cause = error.cause
        error = if cause.is_a?(Temporalio::Error::ApplicationError) && cause.type == Rejected.name
                  { 'type' => Rejected.name, 'message' => cause.message }
                else
                  days = CALL_OPTIONS[:schedule_to_close_timeout] / 86_400
                  { 'type' => Expired.name, 'message' => "Still failing after #{days} days: #{cause.message}" }
                end
        { 'call' => call, 'error' => error, 'failed_at' => failed_at }
      end

      # Hands a call that failed to on_error and the log; never raises.
      def failed(error, call)
        logger.warn("WMS mirror: #{describe(call)} failed: #{error.class}: #{error.message}")
        on_error&.call(error, call)
      rescue StandardError => e
        logger.error("WMS mirror: on_error raised #{e.class}: #{e.message}")
      end

      # What the Temporal UI shows of a call (in its sequence's memo).
      def summary(call)
        call.slice(*MEMO_KEYS)
      end

      def describe(call)
        what = if call.key?('path')
                 "#{call['verb'].to_s.upcase} #{call['path']}"
               else
                 "#{call['endpoint']}.#{call['method']}"
               end
        "#{what} from #{call['source']} (booked at #{call['booked_at']})"
      end

      private

      # Hands the call to its sequence and returns the sequence's workflow id; while Temporal failed less than
      # breaker_seconds ago, raises Unavailable instead of trying it.
      def queue(sequence, call)
        if breaker_open?
          raise Unavailable, "Temporal at #{address} failed less than #{breaker_seconds} s ago (#{@breaker_cause})"
        end

        id = "#{SEQUENCE_PREFIX}-#{sequence}"
        # The RPC's own timeout doesn't cover the connection the first call opens, which a host that drops packets
        # holds for over a minute.
        Timeout.timeout(START_TIMEOUT, Timeout::Error, "Temporal at #{address} didn't answer in #{START_TIMEOUT} s") do
          signal_with_start(id, call)
        end
        id
      rescue Unavailable
        raise
      rescue StandardError, LoadError => e
        @breaker_until = monotonic_now + breaker_seconds
        @breaker_cause = "#{e.class}: #{e.message}"
        raise
      end

      def breaker_open?
        @breaker_until && monotonic_now < @breaker_until
      end

      def monotonic_now
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end

      # Queues the call in its sequence, starting the sequence's workflow if none runs.
      def signal_with_start(id, call)
        temporal = client
        temporal.signal_with_start_workflow(
          'enqueue', call,
          start_workflow_operation: Temporalio::Client::WithStartWorkflowOperation.new(
            WORKFLOW,
            id:, task_queue:, memo: summary(call),
            id_conflict_policy: Temporalio::WorkflowIDConflictPolicy::USE_EXISTING
          ),
          rpc_options: Temporalio::Client::RPCOptions.new(timeout: START_TIMEOUT)
        )
      end

      def call_for(endpoint, method, args, booked_at)
        name = endpoint_name(endpoint)
        resolve(name, method)
        # As the app's JSON (ActiveSupport's as_json in a Rails app) sends it to Plenty: a BigDecimal is "12.5", not
        # Temporal's 0.125e2 or a float, and a symbol key a string.
        { 'endpoint' => name, 'method' => method.to_s, 'args' => JSON.parse(args.to_json),
          'key' => SecureRandom.uuid, 'booked_at' => booked_at, 'source' => source }
      end

      def http_call(verb, path, body, source:, booked_at:, key:)
        verb = verb.to_s.downcase
        raise ArgumentError, "#{verb.upcase} is no write to mirror" unless VERBS.include?(verb)
        raise ArgumentError, 'A mirrored call needs a key' if key.to_s.empty?

        booked_at = Time.iso8601(booked_at) if booked_at.is_a?(String)
        { 'verb' => verb, 'path' => "/#{path.to_s.delete_prefix('/').delete_prefix('rest/')}",
          'body' => JSON.parse(body.to_json), 'key' => key.to_s, 'booked_at' => booked_at.getutc.iso8601(3),
          'source' => source.to_s }
      end

      # The variation a call books: the one its path names, else the variationId of its body or of the body's entries
      # (incomingItems, corrections, redistributions). Calls of several or of none share "misc".
      def sequence_for(call)
        ids = [path_variation(call)].compact
        ids = entries(call).map { |entry| entry['variationId'] } if ids.empty?
        ids = ids.compact.map(&:to_s).uniq
        ids.one? ? "variation-#{ids.first}" : 'misc'
      end

      # Item::Variation::Stock's second argument, or the variation of a raw call's /items/<id>/variations/<id>/....
      def path_variation(call)
        return call['args'][1] if call['endpoint'] == 'Item::Variation::Stock'

        call['path'].to_s[VARIATION_PATH, 1]
      end

      # The bodies of a call and the entries of their lists.
      def entries(call)
        bodies = (call.key?('path') ? [call['body']] : call['args']).flatten.grep(Hash)
        bodies.flat_map { |body| [body, *body.values.grep(Array).flatten.grep(Hash)] }
      end

      # WmsClient's request layer for a raw call: a nameless module, so it is no endpoint of the gem.
      def http
        @http ||= Module.new { include WmsClient::Request }
      end

      # Temporal's client for start, made on first use in each process: Puma forks its workers after boot, and a
      # Temporal runtime doesn't survive a fork.
      def client
        require 'temporalio/client'
        CLIENT_LOCK.synchronize do
          unless @client && @client_pid == Process.pid
            INHERITED << @client if @client
            @client = Temporalio::Client.connect(
              address, namespace,
              lazy_connect: true, logger:, runtime:,
              rpc_retry: Temporalio::Client::Connection::RPCRetryOptions.new(max_elapsed_time: START_TIMEOUT)
            )
            @client_pid = Process.pid
          end
          @client
        end
      end

      # Temporal's runtime (its threads, which live as long as the process) for this process.
      def runtime
        RUNTIME_LOCK.synchronize do
          unless @runtime && @runtime_pid == Process.pid
            INHERITED << @runtime if @runtime
            @runtime = Temporalio::Runtime.new
            @runtime_pid = Process.pid
          end
          @runtime
        end
      end

      def idle(stop)
        logger.info('WMS mirror disabled')
        loop { break if stop.pop(timeout: IDLE_WAKE_UP) }
        nil
      end

      # Temporal's client for the worker, once Temporal answers; nil if a shutdown signal came first.
      def connect(stop)
        delay = 1
        loop do
          return Temporalio::Client.connect(address, namespace, logger:, runtime:)
        rescue StandardError => e
          logger.warn("WMS mirror: Temporal at #{address} can't be reached (#{e.message}), next try in #{delay} s")
          return if stop.pop(timeout: delay)

          delay = [delay * 2, MAX_CONNECT_DELAY].min
        end
      end
    end
  end
end
