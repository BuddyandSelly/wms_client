require 'temporalio/activity'

module WmsClient
  module Mirror
    # Makes one mirrored call to the WMS. Every attempt sends the call's key as Idempotency-Key (and X-Request-ID),
    # so the WMS books it once however often it is tried, and the moment Plenty took it as X-Booked-At, so the WMS
    # books it then, however late it arrives.
    class CallActivity < Temporalio::Activity::Definition
      activity_name 'WmsMirrorCall'

      def execute(call)
        endpoint = Mirror.resolve(call['endpoint'], call['method'])
        headers = { 'Idempotency-Key' => call['key'], 'X-Request-ID' => call['key'],
                    'X-Booked-At' => call['booked_at'] }
        WmsClient.with_headers(headers.compact) { endpoint.public_send(call['method'], *call['args']) }
        nil
      rescue WmsClient::ClientError, WmsClient::ServerError => e
        raise Mirror.refusal(e)
      end
    end
  end
end
