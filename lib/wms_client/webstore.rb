# frozen_string_literal: true

module WmsClient
  module Webstore
    include WmsClient::Endpoint
    include WmsClient::Request

    LIST_WEBSTORES = '/webstores'

    class << self
      def list(headers = {}, &block)
        get(build_endpoint(LIST_WEBSTORES), headers, &block)
      end
    end
  end
end
