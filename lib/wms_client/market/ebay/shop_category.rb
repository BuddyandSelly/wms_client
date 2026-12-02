# frozen_string_literal: true

module WmsClient
  module Market
    module Ebay
      class ShopCategory
        include WmsClient::Endpoint
        include WmsClient::Request

        LIST_MARKET_EBAY_SHOP_CATEGORIES = '/markets/ebay/shop_categories'

        class << self
          def list(headers = {}, &block)
            get(build_endpoint(LIST_MARKET_EBAY_SHOP_CATEGORIES), headers, &block)
          end
        end
      end
    end
  end
end
