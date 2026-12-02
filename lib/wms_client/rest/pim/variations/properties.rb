# frozen_string_literal: true

module WmsClient
  module Rest
    module Pim
      module Variations
        class Properties
          include WmsClient::Endpoint
          include WmsClient::Request

          DELETE_PROPERTIES = '/pim/variations/properties'

          class << self
            def delete(body = [])
              request(:delete, build_endpoint(DELETE_PROPERTIES), body)
            end
          end
        end
      end
    end
  end
end
