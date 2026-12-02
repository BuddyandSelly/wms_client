require 'json'
require 'logger'
require 'securerandom'
require 'time'
require 'timeout'

require 'temporalio/client'
require 'temporalio/error'
require 'temporalio/retry_policy'
require 'temporalio/runtime'
require 'temporalio/worker'
require 'temporalio/workflow'

module WmsClient
  # Sends each Plenty call to the WMS as well, through Temporal, so a call the WMS can't take now (it is down, or a
  # call that should come before this one hasn't arrived yet) is tried again until it can. See the README,
  # "Mirroring Plenty calls through Temporal".
  #
  # The calls for one variation go through one workflow (SequenceWorkflow) and run strictly one after another, in
  # the order the app made them: a correction sets an absolute quantity, so two that swap places leave the wrong one.
  #
  # Needs the temporalio gem (Ruby >= 3.3), which the app adds itself.
  module Mirror
    # The ways a call can fail in the WMS, as Temporal records them: the type of each is its class name.
    class Error < Temporalio::Error::ApplicationError
      def initialize(message, non_retryable: false)
        super(message, type: self.class.name, non_retryable:)
      end
    end

    # The WMS holds too little stock for the call, most likely because a call that came before it in Plenty (a
    # booking-in before a move) hasn't arrived yet. Tried again until it has.
    class StockTooSmall < Error; end

    # The WMS refused the call for good (a validation error, a route it doesn't serve). Not tried again.
    class Rejected < Error
      def initialize(message)
        super(message, non_retryable: true)
      end
    end

    # The call kept failing until CALL_OPTIONS' schedule_to_close_timeout ran out. Only handed to on_error.
    class Expired < Error; end

    # How long, and how often, a call is tried.
    CALL_OPTIONS = {
      start_to_close_timeout: 60,
      schedule_to_close_timeout: 3 * 24 * 60 * 60,
      retry_policy: Temporalio::RetryPolicy.new(
        initial_interval: 1, backoff_coefficient: 2.0, max_interval: 10 * 60,
        non_retryable_error_types: [Rejected.name]
      )
    }.freeze

    # Handing a failed call to on_error, in the worker.
    REPORT_OPTIONS = {
      start_to_close_timeout: 60,
      retry_policy: Temporalio::RetryPolicy.new(max_attempts: 5)
    }.freeze

    # A sequence completes when no call came for this long, and continues as new after this many calls, to keep its
    # history short.
    IDLE = 10 * 60
    CALLS_PER_RUN = 200

    # The longest `start` waits for Temporal, since it runs inline in web requests and jobs.
    START_TIMEOUT = 3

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

    ENABLED = %w[true 1 yes on].freeze

    CLIENT_LOCK = Mutex.new
    RUNTIME_LOCK = Mutex.new
    # The client and runtime a forked process inherited: kept, so the garbage collector never tears down a Temporal
    # runtime whose threads only exist in the parent.
    INHERITED = [] # rubocop:disable Style/MutableConstant

    class << self
      attr_reader :address, :namespace, :task_queue, :on_error
      attr_writer :logger

      # Settings only: it never connects. `start` connects on first use, in each process.
      def configure(enabled:, address:, namespace:, task_queue:, on_error: nil, logger: nil)
        CLIENT_LOCK.synchronize do
          @enabled = ENABLED.include?(enabled.to_s.strip.downcase)
          @address = address
          @namespace = namespace
          @task_queue = task_queue
          @on_error = on_error
          @logger = logger if logger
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
      # The calls of one variation run in the order they were started, in the workflow this returns the id of
      # ("<task_queue>-variation-<id>"); `sequence:` names another one ("<task_queue>-<sequence>"). Pass the body as a
      # Hash (a variable or in braces), as Plenty got it.
      #
      # Returns nil when the mirror is disabled. Never raises: a call it can't hand to Temporal goes to on_error
      # and the log.
      def start(endpoint, method, *args, sequence: nil, **body)
        booked_at = Time.now.utc.iso8601(3)
        args << body unless body.empty?
        return unless enabled?

        call = call_for(endpoint, method, args, booked_at)
        id = "#{task_queue}-#{sequence || sequence_for(call)}"
        # The RPC's own timeout doesn't cover the connection the first call opens, which a host that drops packets
        # holds for over a minute.
        Timeout.timeout(START_TIMEOUT, Timeout::Error, "Temporal at #{address} didn't answer in #{START_TIMEOUT} s") do
          signal_with_start(id, call)
        end
        id
      rescue StandardError => e
        failed(e, call || { 'endpoint' => endpoint.to_s, 'method' => method.to_s, 'args' => args,
                            'booked_at' => booked_at })
        nil
      end

      # Runs the worker of the task queue until SIGINT or SIGTERM. Disabled, it only waits for them, so the worker's
      # deployment can exist where Temporal doesn't (yet); while Temporal can't be reached, it keeps trying.
      def run_worker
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

      # What the Temporal UI shows of a call.
      def summary(call)
        call.slice('endpoint', 'method', 'booked_at')
      end

      def describe(call)
        "#{call['endpoint']}.#{call['method']} (booked at #{call['booked_at']})"
      end

      private

      # Queues the call in its sequence, starting the sequence's workflow if none runs.
      def signal_with_start(id, call)
        client.signal_with_start_workflow(
          'enqueue', call,
          start_workflow_operation: Temporalio::Client::WithStartWorkflowOperation.new(
            SequenceWorkflow,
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
          'key' => SecureRandom.uuid, 'booked_at' => booked_at }
      end

      # The variation a call books: the path's for Item::Variation::Stock, else the variationId of the body or of
      # its entries (incomingItems, corrections, redistributions). Calls of several or of none share "misc".
      def sequence_for(call)
        args = call['args']
        ids = if call['endpoint'] == 'Item::Variation::Stock'
                [args[1]]
              else
                args.grep(Hash).flat_map { |body| [body, *body.values.grep(Array).flatten.grep(Hash)] }
                    .map { |entry| entry['variationId'] }
              end
        ids = ids.compact.map(&:to_s).uniq
        ids.one? ? "variation-#{ids.first}" : 'misc'
      end

      # Temporal's client for `start`, made on first use in each process: Puma forks its workers after boot, and a
      # Temporal runtime doesn't survive a fork.
      def client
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

require 'wms_client/mirror/call_activity'
require 'wms_client/mirror/report_activity'
require 'wms_client/mirror/sequence_workflow'
