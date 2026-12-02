# frozen_string_literal: true

module WmsClient
  module Rest
    module Pim
      module Variations
        class Markets
          include WmsClient::Endpoint
          include WmsClient::Request

          DELETE_MARKETS = '/pim/variations/markets'

          class << self
            def delete(body = [])
              request(:delete, build_endpoint(DELETE_MARKETS), body)
            end
          end
        end
      end
    end
  end
end
