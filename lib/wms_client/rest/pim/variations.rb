# frozen_string_literal: true

module WmsClient
  module Rest
    module Pim
      module Variations
        include WmsClient::Endpoint
        include WmsClient::Request

        UPDATE_VARIATIONS = '/pim/variations'

        autoload :Properties,  'wms_client/rest/pim/variations/properties'
        autoload :SalesPrices, 'wms_client/rest/pim/variations/sales_prices'
        autoload :Markets,     'wms_client/rest/pim/variations/markets'

        class << self
          def update(body = [])
            put(build_endpoint(UPDATE_VARIATIONS), body)
          end
        end
      end
    end
  end
end
