# frozen_string_literal: true

module WmsClient
  module Basket
    include WmsClient::Endpoint
    include WmsClient::Request

    FIND_BASKET = '/basket'

    class << self
      def find(headers = {}, &block)
        get(build_endpoint(FIND_BASKET), headers, &block)
      end
    end
  end
end
