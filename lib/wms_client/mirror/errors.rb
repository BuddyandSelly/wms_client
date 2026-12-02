require 'temporalio/error'

module WmsClient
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
  end
end
