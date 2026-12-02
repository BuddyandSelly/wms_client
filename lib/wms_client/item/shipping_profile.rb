# frozen_string_literal: true

module WmsClient
  module Item
    class ShippingProfile
      include WmsClient::Endpoint
      include WmsClient::Request

      GET_ITEMS_SHIPPING_PROFILE    = '/items/{itemId}/item_shipping_profiles'
      CREATE_ITEMS_SHIPPING_PROFILE = '/items/{itemId}/item_shipping_profiles'
      DELETE_ITEMS_SHIPPING_PROFILE = '/items/{itemId}/item_shipping_profiles/{shippingProfileId}'

      class << self
        def list(item_id, headers = {}, &block)
          get(build_endpoint(GET_ITEMS_SHIPPING_PROFILE, item: item_id), headers, &block)
        end

        def create(item_id, headers = {})
          post(build_endpoint(CREATE_ITEMS_SHIPPING_PROFILE, item: item_id), headers)
        end

        def destroy(item_id, profile_id)
          delete(build_endpoint(DELETE_ITEMS_SHIPPING_PROFILE, item: item_id, shipping_profile: profile_id))
        end
      end
    end
  end
end
