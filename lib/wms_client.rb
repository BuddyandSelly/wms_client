require 'json'

require 'wms_client/version'

module WmsClient
  class ConnectionError < StandardError; end
  class ClientError < ConnectionError; end
  class RedirectionError < ConnectionError; end
  class ServerError < ConnectionError; end
  class ResponseError < ConnectionError; end
  class NotFound < ResponseError; end

  # The one addition to plenty_client's interface: headers sent with every request made inside
  # the block, e.g. an Idempotency-Key, so a call retried from a job books once in the WMS:
  #
  #   WmsClient.with_headers('Idempotency-Key' => "buddy-transfer-#{id}") do
  #     WmsClient::Item::Variation::Stock.update_redistributions(item_id, variation_id, body)
  #   end
  #
  # Per thread; nested blocks add to the outer headers, and the outer ones come back afterwards.
  def self.with_headers(headers)
    previous = Thread.current[:wms_client_headers]
    Thread.current[:wms_client_headers] = (previous || {}).merge(headers.to_h { |name, value| [name.to_s, value.to_s] })
    yield
  ensure
    Thread.current[:wms_client_headers] = previous
  end

  def self.extra_headers
    Thread.current[:wms_client_headers] || {}
  end

  autoload :Config,       'wms_client/config'
  autoload :Constants,    'wms_client/constants'
  autoload :Endpoint,     'wms_client/endpoint'
  autoload :Request,      'wms_client/request'
  # Needs the temporalio gem, which only an app that mirrors adds (see the README).
  autoload :Mirror,       'wms_client/mirror'

  autoload :Account,        'wms_client/account'
  autoload :Accounting,     'wms_client/accounting'
  autoload :Authentication, 'wms_client/authentication'
  autoload :Authorization,  'wms_client/authorization'
  autoload :Basket,         'wms_client/basket'
  autoload :Category,       'wms_client/category'
  autoload :Comment,        'wms_client/comment'
  autoload :Document,       'wms_client/document'
  autoload :Item,           'wms_client/item'
  autoload :ItemSet,        'wms_client/item_set'
  autoload :Listing,        'wms_client/listing'
  autoload :Market,         'wms_client/market'
  autoload :Order,          'wms_client/order'
  autoload :OrderSummary,   'wms_client/order_summary'
  autoload :Payment,        'wms_client/payment'
  autoload :Stock,          'wms_client/stock'
  autoload :Ticket,         'wms_client/ticket'
  autoload :Warehouse,      'wms_client/warehouse'
  autoload :Webstore,       'wms_client/webstore'

  module Concerns
    autoload :RestRoutes, 'wms_client/concerns/rest_routes'
  end

  module Account
    autoload :Contact, 'wms_client/account/contact'
    autoload :Address, 'wms_client/account/address'

    module Contact
      autoload :Address,  'wms_client/account/contact/address'
      autoload :Bank,     'wms_client/account/contact/bank'
      autoload :Type,     'wms_client/account/contact/type'
    end
  end

  module Basket
    autoload :Item, 'wms_client/basket/item'
  end

  module Category
    autoload :Branch,   'wms_client/category/branch'
    autoload :Template, 'wms_client/category/template'
  end

  module Document
    autoload :Category, 'wms_client/document/category'
    autoload :Order,    'wms_client/document/order'
  end

  module Item
    autoload :Attribute,                  'wms_client/item/attribute'
    autoload :Barcode,                    'wms_client/item/barcode'
    autoload :CrossSelling,               'wms_client/item/cross_selling'
    autoload :Image,                      'wms_client/item/image'
    autoload :Manufacturer,               'wms_client/item/manufacturer'
    autoload :Property,                   'wms_client/item/property'
    autoload :PropertyGroup,              'wms_client/item/property_group'
    autoload :PropertyGroupName,          'wms_client/item/property_group_name'
    autoload :SalesPrice,                 'wms_client/item/sales_price'
    autoload :ShippingProfile,            'wms_client/item/shipping_profile'
    autoload :Unit,                       'wms_client/item/unit'
    autoload :UnitName,                   'wms_client/item/unit_name'
    autoload :Variation,                  'wms_client/item/variation'

    module Attribute
      autoload :Name,       'wms_client/item/attribute/name'
      autoload :Value,      'wms_client/item/attribute/value'
      autoload :ValueName,  'wms_client/item/attribute/value_name'
    end

    module Image
      autoload :Availability, 'wms_client/item/image/availability'
      autoload :Name,         'wms_client/item/image/name'
    end

    module Manufacturer
      autoload :Commission, 'wms_client/item/manufacturer/commission'
    end

    module Property
      autoload :MarketReference,  'wms_client/item/property/market_reference'
      autoload :Name,             'wms_client/item/property/name'
    end

    module Variation
      autoload :Barcode,            'wms_client/item/variation/barcode'
      autoload :Bundle,             'wms_client/item/variation/bundle'
      autoload :Category,           'wms_client/item/variation/category'
      autoload :Client,             'wms_client/item/variation/client'
      autoload :DefaultCategory,    'wms_client/item/variation/default_category'
      autoload :Description,        'wms_client/item/variation/description'
      autoload :Image,              'wms_client/item/variation/image'
      autoload :Market,             'wms_client/item/variation/market'
      autoload :MarketIdentNumber,  'wms_client/item/variation/market_ident_number'
      autoload :Property,           'wms_client/item/variation/property'
      autoload :SalesPrice,         'wms_client/item/variation/sales_price'
      autoload :Sku,                'wms_client/item/variation/sku'
      autoload :Stock,              'wms_client/item/variation/stock'
      autoload :Supplier,           'wms_client/item/variation/supplier'
      autoload :Warehouse,          'wms_client/item/variation/warehouse'

      module Property
        autoload :Text, 'wms_client/item/variation/property/text'
      end
    end
  end

  module ItemSet
    autoload :Component,  'wms_client/item_set/component'
    autoload :Config,     'wms_client/item_set/config'
  end

  module Listing
    autoload :LayoutTemplate,       'wms_client/listing/layout_template'
    autoload :Market,               'wms_client/listing/market'
    autoload :OptionTemplate,       'wms_client/listing/option_template'
    autoload :ShippingProfile,      'wms_client/listing/shipping_profile'
    autoload :StockDependenceType,  'wms_client/listing/stock_dependence_type'
    autoload :Type,                 'wms_client/listing/type'

    module Market
      autoload :Directory,      'wms_client/listing/market/directory'
      autoload :Info,           'wms_client/listing/market/info'
      autoload :History,        'wms_client/listing/market/history'
      autoload :Text,           'wms_client/listing/market/text'
    end
  end

  module Market
    autoload :Credentials, 'wms_client/market/credentials'

    module Ebay
      autoload :Authentication, 'wms_client/market/ebay/authentication'
      autoload :PartsFitment,   'wms_client/market/ebay/parts_fitment'
      autoload :ShopCategory,   'wms_client/market/ebay/shop_category'
    end
  end

  module Order
    autoload :ContactWish,      'wms_client/order/contact_wish'
    autoload :CouponCode,       'wms_client/order/coupon_code'
    autoload :Currency,         'wms_client/order/currency'
    autoload :Date,             'wms_client/order/date'
    autoload :Item,             'wms_client/order/item'
    autoload :Property,         'wms_client/order/property'
    autoload :Referrer,         'wms_client/order/referrer'
    autoload :Shipping,         'wms_client/order/shipping'
    autoload :StatusHistory,    'wms_client/order/status_history'

    module CouponCode
      autoload :Contact,    'wms_client/order/coupon_code/contact'
      autoload :Validation, 'wms_client/order/coupon_code/validation'
    end

    module Item
      autoload :Date,         'wms_client/order/item/date'
      autoload :Property,     'wms_client/order/item/property'
      autoload :SerialNumber, 'wms_client/order/item/serial_number'
    end

    module Shipping
      autoload :Country,          'wms_client/order/shipping/country'
      autoload :Information,      'wms_client/order/shipping/information'
      autoload :Package,          'wms_client/order/shipping/package'
      autoload :Profile,          'wms_client/order/shipping/profile'
      autoload :ServiceProvider,  'wms_client/order/shipping/service_provider'
    end
  end

  module Payment
    autoload :Contact,      'wms_client/payment/contact'
    autoload :Method,       'wms_client/payment/method'
    autoload :MethodName,   'wms_client/payment/method_name'
    autoload :Order,        'wms_client/payment/order'
    autoload :Property,     'wms_client/payment/property'
    autoload :Status,       'wms_client/payment/status'
    autoload :Transaction,  'wms_client/payment/transaction'

    module Property
      autoload :Type, 'wms_client/payment/property/type'

      module Type
        autoload :Name, 'wms_client/payment/property/type/name'
      end
    end
  end

  module SalesPrice
    autoload :Account,        'wms_client/sales_price/account'
    autoload :Country,        'wms_client/sales_price/country'
    autoload :Currency,       'wms_client/sales_price/currency'
    autoload :CustomerClass,  'wms_client/sales_price/customer_class'
    autoload :Name,           'wms_client/sales_price/name'
    autoload :OnlineStore,    'wms_client/sales_price/online_store'
    autoload :Referrer,       'wms_client/sales_price/referrer'
  end

  module Warehouse
    autoload :Stock,      'wms_client/warehouse/stock'
    autoload :Management, 'wms_client/warehouse/management'
    autoload :Location,   'wms_client/warehouse/location'

    module Location
      autoload :Dimension,  'wms_client/warehouse/location/dimension'
      autoload :Level,      'wms_client/warehouse/location/level'
    end
  end

  module V2
    module Item
      autoload :Property,      'wms_client/v2/item/property'
      autoload :PropertyGroup, 'wms_client/v2/item/property_group'
    end
  end

  module Rest
    module Pim
      autoload :Variations, 'wms_client/rest/pim/variations'
    end
  end
end
