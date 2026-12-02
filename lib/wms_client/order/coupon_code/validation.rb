# frozen_string_literal: true

module WmsClient
  module Order
    module CouponCode
      class Validation
        include WmsClient::Endpoint
        include WmsClient::Request

        VALIDATE_COUPON = '/orders/coupons/codes/{coupon}'

        class << self
          def update(coupon_string, headers = {}, &block)
            post(build_endpoint(VALIDATE_COUPON, coupon_string: coupon_string), headers, &block)
          end
        end
      end
    end
  end
end
