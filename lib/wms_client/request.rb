require 'faraday'
require 'typhoeus'
# The retry middleware moved out of faraday core in 2.0, and the typhoeus
# adapter out of typhoeus itself.
require 'faraday/retry'
require 'faraday/typhoeus'

module WmsClient
  module Request
    module ClassMethods
      def request(http_method, path, params = {})
        raise ArgumentError, 'http_method or path is missing' if http_method.nil? || path.nil?
        unless %w[post put patch delete get].include?(http_method.to_s)
          raise ArgumentError, "unsupported http_method: #{http_method}"
        end

        login_check unless WmsClient::Config.tokens_valid?

        params = stringify_symbol_keys(params) if params.is_a?(Hash)

        throttle_delay_request

        perform(http_method, path, params)
      end

      def post(path, body = {})
        request(:post, path, body)
      end

      def put(path, body = {})
        request(:put, path, body)
      end

      def patch(path, body = {})
        request(:patch, path, body)
      end

      def delete(path, body = {})
        request(:delete, path, body)
      end

      def get(path, params = {})
        page = 1
        rval_array = []
        if block_given?
          loop do
            response = request(:get, path, params.merge('page' => page))
            yield response['entries']
            break if response['isLastPage'] == true

            page += 1
          end
        else
          rval_array = request(:get, path, { 'page' => page }.merge(params))
        end
        return rval_array.flatten if rval_array.is_a?(Array)

        rval_array
      end

      private

      def stringify_symbol_keys(hash)
        new_hash = {}
        hash.each do |k, v|
          k = k.to_s if k.is_a?(Symbol)
          new_hash[k] = v
        end
        new_hash
      end

      def login_check
        WmsClient::Config.validate_credentials
        result = perform(:post, '/login', username: WmsClient::Config.api_user,
                                          password: WmsClient::Config.api_password)
        WmsClient::Config.access_token  = result['accessToken']
        WmsClient::Config.refresh_token = result['refreshToken']
        WmsClient::Config.expiry_date   = Time.now + result['expiresIn']
      end

      def perform(http_method, path, params = {})
        conn = Faraday.new(url: WmsClient::Config.site_url) do |faraday|
          faraday = headers(faraday)
          if WmsClient::Config.log
            faraday.response :logger do |logger|
              logger.filter(/password=([^&]+)/, 'password=[FILTERED]')
            end
          end
          # Retry 429 (rate-limited) and 503 with capped, jittered exponential backoff so a
          # transient throttle doesn't abort the whole run. Plenty's short window resets in
          # ~1s, so 0.5s -> 1s -> 2s clears it within a retry or two, and the jitter de-syncs
          # racing client instances. POST/PUT/DELETE are safe to retry on 429: a rate-limited
          # request was rejected, not processed.
          faraday.request :retry,
                          max: WmsClient::Config.attempt_count,
                          interval: 0.5,
                          interval_randomness: 0.5,
                          backoff_factor: 2,
                          max_interval: 30,
                          retry_statuses: [429, 503],
                          methods: %i[get post put patch delete]
        end
        conn.adapter :typhoeus
        conn.options.open_timeout = WmsClient::Config.open_timeout
        conn.options.timeout      = WmsClient::Config.timeout
        verb = http_method.to_s.downcase
        # DELETE with an Array body (used by /pim/variations/* bulk-delete endpoints)
        # needs the JSON body set explicitly via the block form, because Faraday's
        # `conn.delete(url, params)` treats the 2nd arg as query params, not a body.
        # Legacy DELETE callers pass a Hash and rely on the query-param behavior, so
        # those go through the standard send path unchanged.
        if verb == 'delete' && params.is_a?(Array)
          body = params.to_json
          response = conn.delete(base_url(path)) { |req| req.body = body }
        else
          params = params.to_json unless %w[get delete].include?(verb)
          response = conn.send(verb, base_url(path), params)
        end
        throttle_check_short_period(response)
        assert_success_status_code(response)
        parse_body(response)
      end

      def headers(adapter)
        adapter.headers['Content-type'] = 'application/json'
        unless WmsClient::Config.access_token.nil?
          adapter.headers['Authorization'] = "Bearer #{WmsClient::Config.access_token}"
        end
        adapter.headers['Accept'] = 'application/x.plentymarkets.v1+json'
        WmsClient.extra_headers.each { |name, value| adapter.headers[name] = value }
        adapter
      end

      def base_url(path)
        uri = URI(WmsClient::Config.site_url)
        # The only deviation from plenty_client: keep a non-default port (the WMS runs on
        # http://localhost:3040 in development); plenty_client always drops it.
        port = uri.port == uri.default_port ? '' : ":#{uri.port}"
        url = "#{uri.scheme}://#{uri.host}#{port}/rest"
        url += path.start_with?('/') ? path : "/#{path}"
        url
      end

      # 2017-12-04 DO: there has to be a supervisor watching over the users limits
      #                BEFORE the request actually happens
      #                response_header is after the request and useless if you have multiple instances of the Client
      def throttle_check_short_period(response_header)
        short_calls_left = response_header['X-Plenty-Global-Short-Period-Calls-Left']
        short_seconds_left = response_header['X-Plenty-Global-Short-Period-Decay']
        return if short_calls_left&.empty? || short_seconds_left&.empty?
        return if short_calls_left.to_i > 1

        WmsClient::Config.request_wait_until = Time.now + short_seconds_left.to_i
      end

      def throttle_delay_request
        delay_time = WmsClient::Config.request_wait_until
        return unless delay_time
        return if Time.now > delay_time

        wait_until = (delay_time - Time.now)
        $stdout.write "Plenty client => delaying request:  #{wait_until} seconds"
        sleep(wait_until.round)
      end

      def parse_body(response)
        return nil if response.body.strip == ''

        content_type = response.env.response_headers['Content-Type']
        case content_type
        when %r{(?:application|text)/json}
          json = JSON.parse(response.body)
          errors = error_check(json)
          raise WmsClient::NotFound, errors if errors.is_a?(String) && errors =~ /no query results/i
          raise WmsClient::ResponseError, errors if errors && !errors.empty?

          json
        when %r{application/pdf}
          response.body
        else
          raise WmsClient::ResponseError, "unsupported response Content-Type: #{content_type}"
        end
      rescue JSON::ParserError
        raise WmsClient::ResponseError, 'invalid response'
      end

      def error_check(response)
        return if response.nil? || response.empty?

        response = response.first if response.is_a?(Array)
        return unless response.is_a?(Hash) && response.key?('error')

        check_for_invalid_credentials(response)
        extract_message(response)
      end

      def check_for_invalid_credentials(response)
        raise WmsClient::Config::InvalidCredentials if response['error'] == 'invalid_credentials'
      end

      def extract_message(response)
        errors = response['validation_errors']
        return response.dig('error', 'message') if errors.nil? || errors.empty?

        # Plenty sends validation errors either keyed by field or as a list, and
        # a list can hold the same per-field hashes or plain messages.
        messages = case errors
                   when Hash then errors.values
                   when Array then errors.map { |error| error.is_a?(Hash) ? error.values : error }
                   else [errors]
                   end
        messages.flatten.join(', ')
      end

      def assert_success_status_code(response)
        case response.status
        when 300..399
          raise RedirectionError, "Invalid response: HTTP status: #{response.status}: #{response.body}"
        when 400..499
          raise ClientError, "Invalid response: HTTP status: #{response.status}: #{response.body}"
        when 500..599
          raise ServerError, "Invalid response: HTTP status: #{response.status}: #{response.body}"
        end
      end
    end

    def self.included(base)
      base.extend(ClassMethods)
    end
  end
end
