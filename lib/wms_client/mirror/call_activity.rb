require 'temporalio/activity'

module WmsClient
  module Mirror
    # Makes one mirrored call to the WMS. Every attempt sends the call's key as Idempotency-Key (and X-Request-ID),
    # so the WMS books it once however often it is tried, the moment it was booked in Plenty as X-Booked-At, so the
    # WMS books it then, however late it arrives, and the app it came from as X-Mirror-Source.
    class CallActivity < Temporalio::Activity::Definition
      activity_name 'WmsMirrorCall'

      def execute(call)
        headers = { 'Idempotency-Key' => call['key'], 'X-Request-ID' => call['key'],
                    'X-Booked-At' => call['booked_at'], 'X-Mirror-Source' => call['source'] }
        WmsClient.with_headers(headers.compact) { Mirror.perform(call) }
        nil
      rescue WmsClient::ClientError, WmsClient::ServerError => e
        raise Mirror.refusal(e)
      end
    end
  end
end
