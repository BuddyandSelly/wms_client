module WmsClient
  class Config
    class NoCredentials < StandardError; end
    class NoToken < StandardError; end
    class NoPlentyId < StandardError; end
    class InvalidCredentials < StandardError; end

    # When expiry_date is less than this many seconds from now, it should renew API keys
    LOGIN_RENEW_BUFFER = 60
    ATTEMPT_COUNT = 3

    # Per-request HTTP timeouts in seconds. Without these, a hung Plenty connection
    # blocks the caller indefinitely (the socket never errors, so retries never fire).
    OPEN_TIMEOUT = 5
    TIMEOUT = 30

    class << self
      attr_accessor :site_url, :api_user, :api_password, :access_token, :refresh_token, :log, :expiry_date, :plenty_id,
                    :request_wait_until
      attr_writer :attempt_count, :open_timeout, :timeout

      def validate_credentials
        raise NoCredentials if site_url.nil? || api_user.nil? || api_password.nil?
      end

      def tokens_present?
        !access_token.nil? && !refresh_token.nil?
      end

      def attempt_count
        @attempt_count || ATTEMPT_COUNT
      end

      def open_timeout
        @open_timeout || OPEN_TIMEOUT
      end

      def timeout
        @timeout || TIMEOUT
      end

      def tokens_valid?
        tokens_present? &&
          expiry_date.instance_of?(Time) &&
          expiry_date > Time.now &&
          (expiry_date - Time.now > LOGIN_RENEW_BUFFER)
      end
    end
  end
end
