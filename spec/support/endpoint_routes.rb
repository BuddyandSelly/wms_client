# frozen_string_literal: true

# Every endpoint method the gem exposes, with the verb it sends and the path it
# builds. The gem is mostly a table of PlentyMarkets routes, so this is the table
# of what those routes have to come out as - a typo in a route constant or in a
# build_endpoint key cannot pass unnoticed.
#
# A row is [method, arguments, verb, path] and optionally a fifth element for the
# payload, which is the second argument the verb receives:
#
#   omitted  the empty hash the method forwards as headers or as a body
#   :none    the method sends no payload at all
#   []       the bulk endpoints, which take an array of objects
#
# String arguments are the ones the route interpolates as-is (a language, a
# currency, a coupon code); the numbered ones are ids.
module EndpointRoutes
  NO_PAYLOAD = :none

  ALL = {
    'WmsClient::Account' => [
      [:create, [], :post, '/accounts'],
      [:destroy, [1], :delete, '/accounts/1'],
      [:find, [1], :get, '/accounts/1'],
      [:list, [], :get, '/accounts'],
      [:list_contacts, [1], :get, '/accounts/1/contacts'],
      [:login, [], :post, '/account/login'],
      [:logout, [], :post, '/account/logout'],
      [:refresh_login, [], :post, '/account/login/refresh'],
      [:update, [1], :put, '/accounts/1']
    ],
    'WmsClient::Account::Address' => [
      [:create, [], :post, '/accounts/addresses'],
      [:destroy, [1], :delete, '/accounts/addresses/1'],
      [:find, [1], :get, '/accounts/addresses/1'],
      [:update, [1], :put, '/accounts/addresses/1']
    ],
    'WmsClient::Account::Contact' => [
      [:create, [], :post, '/accounts/contacts'],
      [:destroy, [1], :delete, '/accounts/contacts/1'],
      [:find, [1], :get, '/accounts/contacts/1'],
      [:list, [], :get, '/accounts/contacts'],
      [:update, [1], :put, '/accounts/contacts/1']
    ],
    'WmsClient::Account::Contact::Address' => [
      [:create, [1], :post, '/accounts/contacts/1/addresses'],
      [:destroy, [1, 2], :delete, '/accounts/contacts/1/addresses/2'],
      [:list, [1, 2], :get, '/accounts/contacts/1/addresses/2'],
      [:update, [1, 2], :put, '/accounts/contacts/1/addresses/2'],
      [:update_primary, [1, 2, 3], :put, '/accounts/contacts/1/addresses/2/types/3/primary']
    ],
    'WmsClient::Account::Contact::Bank' => [
      [:create, [], :post, '/accounts/contacts/banks'],
      [:destroy, [1], :delete, '/accounts/contacts/banks/1'],
      [:find, [1], :get, '/accounts/contacts/banks/1'],
      [:list, [1], :get, '/accounts/contacts/1/banks'],
      [:update, [1], :put, '/accounts/contacts/banks/1']
    ],
    'WmsClient::Account::Contact::Type' => [
      [:create, [], :post, '/accounts/contacts/types'],
      [:destroy, [1], :delete, '/accounts/contacts/types/1'],
      [:find, [1], :get, '/accounts/contacts/types/1'],
      [:list, [], :get, '/accounts/contacts/types'],
      [:update, [1], :put, '/accounts/contacts/types/1']
    ],
    'WmsClient::Accounting' => [
      [:list, [], :get, '/vat'],
      [:list_for_country, [1, 2], :get, '/vat/locations/1/countries/2'],
      [:list_for_location, [1], :get, '/vat/locations/1'],
      [:standard, [], :get, '/vat/standard']
    ],
    'WmsClient::Authentication' => [
      [:access_token, [], :get, '/oauth/access_token'],
      [:client_access_token, [], :post, '/client-login'],
      [:login, [], :post, '/login'],
      [:login_refresh, [], :post, '/login/refresh'],
      [:logout, [], :post, '/logout']
    ],
    'WmsClient::Authorization' => [
      [:list, [], :get, '/authorized_user'],
      [:list_with_ui_config, [], :get, '/user/authorized_user_with_ui_config']
    ],
    'WmsClient::Basket' => [
      [:find, [], :get, '/basket']
    ],
    'WmsClient::Basket::Item' => [
      [:create, [], :post, '/basket/items'],
      [:list, [], :get, '/basket/items']
    ],
    'WmsClient::Category' => [
      [:create, [], :post, '/categories'],
      [:destroy, [1], :delete, '/categories/1'],
      [:destroy_clients, [1], :delete, '/categories/1/clients'],
      [:destroy_details, [1], :delete, '/categories/1/details'],
      [:find, [1], :get, '/categories/1'],
      [:list, [], :get, '/categories'],
      [:update, [1], :put, '/categories/1'],
      [:update_all, [], :put, '/categories']
    ],
    'WmsClient::Category::Branch' => [
      [:find, [1], :get, '/category_branches/1'],
      [:list, [], :get, '/category_branches']
    ],
    'WmsClient::Category::Template' => [
      [:destroy, [1], :delete, '/categories/1/templates'],
      [:list, [1], :get, '/categories/1/templates'],
      [:update, [1], :put, '/categories/1/templates']
    ],
    'WmsClient::Comment' => [
      [:create, [], :post, '/comments'],
      [:destroy, [1], :delete, '/comments/1'],
      [:find, [1], :get, '/comments/1'],
      [:list, [1, 2], :get, '/comments/1/2']
    ],
    'WmsClient::Document' => [
      [:download, [1], :get, '/documents/1']
    ],
    'WmsClient::Document::Category' => [
      [:destroy, [1, 2], :delete, '/categories/1/documents/2'],
      [:download, [1], :get, '/categories/1/documents/downloads'],
      [:list, [1], :get, '/categories/1/documents/'],
      [:upload, [1], :post, '/categories/1/documents']
    ],
    'WmsClient::Document::Order' => [
      [:download, [1, 2], :get, '/orders/1/documents/downloads/2'],
      [:download_by_type, [1], :get, '/orders/documents/downloads/1'],
      [:list, [1, 2], :get, '/orders/1/documents/2'],
      [:list_by_type, [1], :get, '/orders/documents/1'],
      [:upload, [1, 2], :post, '/orders/1/documents/2']
    ],
    'WmsClient::Item' => [
      [:create, [], :post, '/items'],
      [:destroy, [1], :delete, '/items/1'],
      [:find, [1], :get, '/items/1'],
      [:list, [], :get, '/items'],
      [:update, [1], :put, '/items/1']
    ],
    'WmsClient::Item::Attribute' => [
      [:create, [], :post, '/items/attributes'],
      [:destroy, [1], :delete, '/items/attributes/1', NO_PAYLOAD],
      [:find, [1], :get, '/items/attributes/1'],
      [:list, [], :get, '/items/attributes'],
      [:update, [1], :post, '/items/attributes/1']
    ],
    'WmsClient::Item::Attribute::Name' => [
      [:create, [1], :post, '/items/attributes/1/names'],
      [:destroy, [1, 'en'], :delete, '/items/attributes/1/names/en', NO_PAYLOAD],
      [:find, [1, 'en'], :get, '/items/attributes/1/names/en'],
      [:list, [1], :get, '/items/attributes/1/names'],
      [:update, [1, 'en'], :put, '/items/attributes/1/names/en']
    ],
    'WmsClient::Item::Attribute::Value' => [
      [:create, [1], :post, '/items/attributes/1/values'],
      [:destroy, [1, 2], :delete, '/items/attributes/1/values/2', NO_PAYLOAD],
      [:find, [1, 2], :get, '/items/attributes/1/values/2'],
      [:list, [1], :get, '/items/attributes/1/values'],
      [:update, [1, 2], :put, '/items/attributes/1/values/2']
    ],
    'WmsClient::Item::Attribute::ValueName' => [
      [:create, [1], :post, '/items/attribute_values/1/names'],
      [:destroy, [1, 'en'], :delete, '/items/attribute_values/1/names/en', NO_PAYLOAD],
      [:find, [1, 'en'], :get, '/items/attribute_values/1/names/en'],
      [:list, [1], :get, '/items/attribute_values/1/names'],
      [:update, [1, 'en'], :put, '/items/attribute_values/1/names/en']
    ],
    'WmsClient::Item::Barcode' => [
      [:activate_referrer, [1], :post, '/items/barcodes/1/referrer'],
      [:create, [], :post, '/items/barcodes'],
      [:deactivate_referrer, [1, 2], :delete, '/items/barcodes/1/referrer/2', NO_PAYLOAD],
      [:destroy, [1], :delete, '/items/barcodes/1', NO_PAYLOAD],
      [:find, [1], :get, '/items/barcodes/1'],
      [:list, [], :get, '/items/barcodes'],
      [:list_by_referrer, [1], :get, '/items/barcodes/referrer/1'],
      [:list_by_type, [1], :get, '/items/barcodes/type/1'],
      [:update, [1], :post, '/items/barcodes/1']
    ],
    'WmsClient::Item::CrossSelling' => [
      [:create, [1], :post, '/items/1/item_cross_selling'],
      [:destroy, [1, 2], :delete, '/items/1/item_cross_selling/2', NO_PAYLOAD],
      [:list, [1], :get, '/items/1/item_cross_selling']
    ],
    'WmsClient::Item::Image' => [
      [:create, [1], :post, '/items/1/images/upload'],
      [:destroy, [1, 2], :delete, '/items/1/images/2', NO_PAYLOAD],
      [:find, [1, 2], :get, '/items/1/images/2'],
      [:list, [1], :get, '/items/1/images'],
      [:list_variation_images, [1, 2], :get, '/items/1/variations/2/images'],
      [:update, [1, 2], :put, '/items/1/images/2'],
      [:upload, [1], :post, '/items/1/images/upload']
    ],
    'WmsClient::Item::Image::Availability' => [
      [:create, [1, 2], :post, '/items/1/images/2/availabilities'],
      [:destroy, [1, 2], :delete, '/items/1/images/2/availabilities', NO_PAYLOAD],
      [:list, [1, 2], :get, '/items/1/images/2/availabilities']
    ],
    'WmsClient::Item::Image::Name' => [
      [:create, [1, 2], :post, '/items/1/images/2/names'],
      [:destroy, [1, 2, 'en'], :delete, '/items/1/images/2/names/en', NO_PAYLOAD],
      [:find, [1, 2, 'en'], :get, '/items/1/images/2/names/en'],
      [:list, [1, 2], :get, '/items/1/images/2/names'],
      [:update, [1, 2, 'en'], :put, '/items/1/images/2/names/en']
    ],
    'WmsClient::Item::Manufacturer' => [
      [:create, [], :post, '/items/manufacturers'],
      [:destroy, [1], :delete, '/items/manufacturers/1', NO_PAYLOAD],
      [:find, [1], :get, '/items/manufacturers/1'],
      [:list, [], :get, '/items/manufacturers'],
      [:update, [1], :put, '/items/manufacturers/1']
    ],
    'WmsClient::Item::Manufacturer::Commission' => [
      [:create, [1], :post, '/items/manufacturers/1/commissions'],
      [:destroy, [1, 2], :delete, '/items/manufacturers/1/commissions/2', NO_PAYLOAD],
      [:find, [1, 2], :get, '/items/manufacturers/1/commissions/2'],
      [:list, [1], :get, '/items/manufacturers/1/commissions'],
      [:update, [1, 2], :put, '/items/manufacturers/1/commissions/2']
    ],
    'WmsClient::Item::Property' => [
      [:create, [], :post, '/items/properties'],
      [:destroy, [1], :delete, '/items/properties/1', NO_PAYLOAD],
      [:find, [1], :get, '/items/properties/1'],
      [:list, [], :get, '/items/properties'],
      [:update, [1], :put, '/items/properties/1']
    ],
    'WmsClient::Item::Property::MarketReference' => [
      [:create, [1], :post, '/items/properties/1/market_references'],
      [:destroy, [1, 2], :delete, '/items/properties/1/market_references/2', NO_PAYLOAD],
      [:find, [1, 2], :get, '/items/properties/1/market_references/2'],
      [:list, [1], :get, '/items/properties/1/market_references'],
      [:update, [1, 2], :put, '/items/properties/1/market_references/2']
    ],
    'WmsClient::Item::Property::Name' => [
      [:create, [1], :post, '/items/properties/1/names'],
      [:destroy, [1, 'en'], :delete, '/items/properties/1/names/en', NO_PAYLOAD],
      [:find, [1, 'en'], :get, '/items/properties/1/names/en'],
      [:list, [1], :get, '/items/properties/1/names'],
      [:update, [1, 'en'], :put, '/items/properties/1/names/en']
    ],
    'WmsClient::Item::PropertyGroup' => [
      [:create, [], :post, '/items/property_groups'],
      [:destroy, [1], :delete, '/items/property_groups/1', NO_PAYLOAD],
      [:find, [1], :get, '/items/property_groups/1'],
      [:list, [], :get, '/items/property_groups'],
      [:update, [1], :put, '/items/property_groups/1']
    ],
    'WmsClient::Item::PropertyGroupName' => [
      [:create, [1], :post, 'items/property_groups/1/names'],
      [:destroy, [1, 'en'], :delete, 'items/property_groups/1/names/en', NO_PAYLOAD],
      [:find, [1, 'en'], :get, 'items/property_groups/1/names/en'],
      [:list, [1], :get, 'items/property_groups/1/names'],
      [:update, [1, 'en'], :put, 'items/property_groups/1/names/en']
    ],
    'WmsClient::Item::SalesPrice' => [
      [:create, [], :post, '/items/sales_prices'],
      [:destroy, [1], :delete, '/items/sales_prices/1', NO_PAYLOAD],
      [:find, [1], :get, '/items/sales_prices/1'],
      [:list, [], :get, '/items/sales_prices'],
      [:update, [1], :put, '/items/sales_prices/1']
    ],
    'WmsClient::Item::ShippingProfile' => [
      [:create, [1], :post, '/items/1/item_shipping_profiles'],
      [:destroy, [1, 2], :delete, '/items/1/item_shipping_profiles/2', NO_PAYLOAD],
      [:list, [1], :get, '/items/1/item_shipping_profiles']
    ],
    'WmsClient::Item::Unit' => [
      [:create, [], :post, '/items/units'],
      [:destroy, [1], :delete, '/items/units/1', NO_PAYLOAD],
      [:find, [1], :get, '/items/units/1'],
      [:list, [], :get, '/items/units'],
      [:update, [1], :put, '/items/units/1']
    ],
    'WmsClient::Item::UnitName' => [
      [:create, [1], :post, '/item/units/1/names'],
      [:destroy, [1, 'en'], :delete, '/item/units/1/names/en', NO_PAYLOAD],
      [:find, [1, 'en'], :get, '/item/units/1/names/en'],
      [:list, [1], :get, '/item/units/1/names'],
      [:update, [1, 'en'], :put, '/item/units/1/names/en']
    ],
    'WmsClient::Item::Variation' => [
      [:all, [], :get, '/items/variations'],
      [:create, [1], :post, '/items/1/variations'],
      [:destroy, [1, 2], :delete, '/items/1/variations/2', NO_PAYLOAD],
      [:find, [1, 2], :get, '/items/1/variations/2'],
      [:list, [1], :get, '/items/1/variations'],
      [:update, [1, 2], :put, '/items/1/variations/2']
    ],
    'WmsClient::Item::Variation::Barcode' => [
      [:create, [1, 2], :post, '/items/1/variations/2/variation_barcodes'],
      [:destroy, [1, 2, 3], :delete, '/items/1/variations/2/variation_barcodes/3', NO_PAYLOAD],
      [:find, [1, 2, 3], :get, '/items/1/variations/2/variation_barcodes/3'],
      [:list, [1, 2], :get, '/items/1/variations/2/variation_barcodes'],
      [:update, [1, 2, 3], :put, '/items/1/variations/2/variation_barcodes/3']
    ],
    'WmsClient::Item::Variation::Bundle' => [
      [:create, [1, 2], :post, '/items/1/variations/2/variation_bundles'],
      [:destroy, [1, 2, 3], :delete, '/items/1/variations/2/variation_bundles/3', NO_PAYLOAD],
      [:find, [1, 2, 3], :get, '/items/1/variations/2/variation_bundles/3'],
      [:list, [1, 2], :get, '/items/1/variations/2/variation_bundles'],
      [:update, [1, 2, 3], :put, '/items/1/variations/2/variation_bundles/3']
    ],
    'WmsClient::Item::Variation::Category' => [
      [:bulk_assign, [{}], :post, '/items/variations/variation_categories'],
      [:create, [1, 2], :post, '/items/1/variations/2/variation_categories'],
      [:destroy, [1, 2, 3], :delete, '/items/1/variations/2/variation_categories/3', NO_PAYLOAD],
      [:find, [1, 2, 3], :get, '/items/1/variations/2/variation_categories/3'],
      [:list, [1, 2], :get, '/items/1/variations/2/variation_categories'],
      [:update, [1, 2, 3], :put, '/items/1/variations/2/variation_categories/3']
    ],
    'WmsClient::Item::Variation::Client' => [
      [:create, [1, 2], :post, '/items/1/variations/2/variation_clients'],
      [:destroy, [1, 2, 3], :delete, '/items/1/variations/2/variation_clients/3', NO_PAYLOAD],
      [:list, [1, 2], :get, '/items/1/variations/2/variation_clients']
    ],
    'WmsClient::Item::Variation::DefaultCategory' => [
      [:create, [1, 2], :post, '/items/1/variations/2/variation_default_categories'],
      [:destroy, [1, 2, 3], :delete, '/items/1/variations/2/variation_default_categories/3', NO_PAYLOAD],
      [:find, [1, 2, 3], :get, '/items/1/variations/2/variation_default_categories/3'],
      [:list, [1, 2], :get, '/items/1/variations/2/variation_default_categories']
    ],
    'WmsClient::Item::Variation::Description' => [
      [:create, [1, 2], :post, '/items/1/variations/2/descriptions'],
      [:destroy, [1, 2, 'en'], :delete, '/items/1/variations/2/descriptions/en', NO_PAYLOAD],
      [:find, [1, 2, 'en'], :get, '/items/1/variations/2/descriptions/en'],
      [:list, [1, 2], :get, '/items/1/variations/2/descriptions'],
      [:update, [1, 2, 'en'], :put, '/items/1/variations/2/descriptions/en']
    ],
    'WmsClient::Item::Variation::Image' => [
      [:create, [1, 2], :post, '/items/1/variations/2/variation_images'],
      [:destroy, [1, 2, 3], :delete, '/items/1/variations/2/variation_images/3', NO_PAYLOAD],
      [:list_images_image_links, [1, 2], :get, '/items/1/images/2/variation_images'],
      [:list_items_image_links, [1], :get, '/items/1/variation_images'],
      [:list_variations_image_links, [1, 2], :get, '/items/1/variations/2/variation_images']
    ],
    'WmsClient::Item::Variation::Market' => [
      [:create, [1, 2], :post, '/items/1/variations/2/variation_markets'],
      [:destroy, [1, 2, 3], :delete, '/items/1/variations/2/variation_markets/3', NO_PAYLOAD],
      [:list, [1, 2], :get, '/items/1/variations/2/variation_markets']
    ],
    'WmsClient::Item::Variation::MarketIdentNumber' => [
      [:create, [1, 2], :post, '/items/1/variations/2/market_ident_numbers'],
      [:destroy, [1, 2, 3], :delete, '/items/1/variations/2/market_ident_numbers/3', NO_PAYLOAD],
      [:find, [1, 2, 3], :get, '/items/1/variations/2/market_ident_numbers/3'],
      [:list, [1, 2], :get, '/items/1/variations/2/market_ident_numbers'],
      [:update, [1, 2, 3], :put, '/items/1/variations/2/market_ident_numbers/3']
    ],
    'WmsClient::Item::Variation::Property' => [
      [:bulk_create, [], :post, '/items/variations/variation_properties'],
      [:bulk_update, [], :put, '/items/variations/variation_properties'],
      [:create, [1, 2], :post, '/items/1/variations/2/variation_properties'],
      [:destroy, [1, 2, 3], :delete, '/items/1/variations/2/variation_properties/3', NO_PAYLOAD],
      [:destroy_all, [1, 2], :delete, '/items/1/variations/2/variation_properties', NO_PAYLOAD],
      [:find, [1, 2, 3], :get, '/items/1/variations/2/variation_properties/3'],
      [:list, [1, 2], :get, '/items/1/variations/2/variation_properties'],
      [:update, [1, 2, 3], :put, '/items/1/variations/2/variation_properties/3']
    ],
    'WmsClient::Item::Variation::Property::Text' => [
      [:create, [1, 2, 3], :post, '/items/1/variations/2/variation_properties/3/texts'],
      [:destroy, [1, 2, 3, 'en'], :delete, '/items/1/variations/2/variation_properties/3/texts/en', NO_PAYLOAD],
      [:find, [1, 2, 3], :get, '/items/1/variations/2/variation_properties/3/texts'],
      [:find_by_language, [1, 2, 3, 'en'], :get, '/items/1/variations/2/variation_properties/3/texts/en'],
      [:update, [1, 2, 3, 'en'], :put, '/items/1/variations/2/variation_properties/3/texts/en']
    ],
    'WmsClient::Item::Variation::SalesPrice' => [
      [:bulk_update, [], :put, '/items/variations/variation_sales_prices'],
      [:create, [1, 2], :post, '/items/1/variations/2/variation_sales_prices'],
      [:destroy, [1, 2, 3], :delete, '/items/1/variations/2/variation_sales_prices/3', NO_PAYLOAD],
      [:find, [1, 2, 3], :get, '/items/1/variations/2/variation_sales_prices/3'],
      [:list, [1, 2], :get, '/items/1/variations/2/variation_sales_prices'],
      [:update, [1, 2, 3], :put, '/items/1/variations/2/variation_sales_prices/3']
    ],
    'WmsClient::Item::Variation::Sku' => [
      [:create, [1, 2], :post, '/items/1/variations/2/variation_skus'],
      [:destroy, [1, 2, 3], :delete, '/items/1/variations/2/variation_skus/3', NO_PAYLOAD],
      [:find, [1, 2, 3], :get, '/items/1/variations/2/variation_skus/3'],
      [:list, [1, 2], :get, '/items/1/variations/2/variation_skus'],
      [:update, [1, 2, 3], :put, '/items/1/variations/2/variation_skus/3']
    ],
    'WmsClient::Item::Variation::Stock' => [
      [:list, [1, 2], :get, '/items/1/variations/2/stock'],
      [:list_stock_movements, [1, 2], :get, '/items/1/variations/2/stock/movements'],
      [:list_storage_locations, [1, 2], :get, '/items/1/variations/2/stock/storageLocations'],
      [:update_corrections, [1, 2], :put, '/items/1/variations/2/stock/correction'],
      [:update_incoming_items, [1, 2], :put, '/items/1/variations/2/stock/bookIncomingItems'],
      [:update_redistributions, [1, 2], :put, '/items/1/variations/2/stock/redistribute']
    ],
    'WmsClient::Item::Variation::Supplier' => [
      [:create, [1, 2], :post, '/items/1/variations/2/variation_suppliers'],
      [:destroy, [1, 2, 3], :delete, '/items/1/variations/2/variation_suppliers/3', NO_PAYLOAD],
      [:find, [1, 2, 3], :get, '/items/1/variations/2/variation_suppliers/3'],
      [:list, [1, 2], :get, '/items/1/variations/2/variation_suppliers'],
      [:update, [1, 2, 3], :put, '/items/1/variations/2/variation_suppliers/3']
    ],
    'WmsClient::Item::Variation::Warehouse' => [
      [:create, [1, 2], :post, '/items/1/variations/2/variation_warehouses'],
      [:destroy, [1, 2, 3], :delete, '/items/1/variations/2/variation_warehouses/3', NO_PAYLOAD],
      [:find, [1, 2, 3], :get, '/items/1/variations/2/variation_warehouses/3'],
      [:list, [1, 2], :get, '/items/1/variations/2/variation_warehouses'],
      [:update, [1, 2, 3], :put, '/items/1/variations/2/variation_warehouses/3']
    ],
    'WmsClient::ItemSet' => [
      [:create, [], :post, '/item_sets'],
      [:destroy, [1], :put, '/item_sets/1'],
      [:destroy_sets, [], :put, '/item_sets'],
      [:find, [1], :get, '/item_sets/1'],
      [:list, [], :get, '/item_sets'],
      [:update, [1], :put, '/item_sets/1'],
      [:update_sets, [], :put, '/item_sets']
    ],
    'WmsClient::ItemSet::Component' => [
      [:create, [1], :post, '/item_sets/1/components'],
      [:destroy_item_set_component, [1, 2], :delete, '/item_sets/1/components/2'],
      [:destroy_item_sets_components, [1], :delete, '/item_sets/1/components'],
      [:list_item_set_component, [1, 2], :get, '/item_sets/1/components/2'],
      [:list_item_sets_components, [1], :get, '/item_sets/1/components'],
      [:update_item_set_component, [1, 2], :put, '/item_sets/1/components/2'],
      [:update_item_sets_components, [1], :put, '/item_sets/1/components']
    ],
    'WmsClient::ItemSet::Config' => [
      [:find, [1], :get, '/item_sets/1/config'],
      [:update, [1], :put, '/item_sets/1/config']
    ],
    'WmsClient::Listing' => [
      [:create, [], :post, '/listings'],
      [:destroy, [1], :delete, '/listings/1'],
      [:find, [1], :get, '/listings/1'],
      [:list, [], :get, '/listings'],
      [:update, [1], :post, '/listings/1']
    ],
    'WmsClient::Listing::LayoutTemplate' => [
      [:create, [], :post, '/listings/layout_templates'],
      [:destroy, [1], :delete, '/listings/layout_templates/1'],
      [:find, [1], :get, '/listings/layout_templates/1']
    ],
    'WmsClient::Listing::Market' => [
      [:create, [], :post, '/listings/markets'],
      [:destroy, [1], :delete, '/listings/markets/1'],
      [:find, [1], :get, '/listings/markets/1'],
      [:list, [], :get, '/listings/markets'],
      [:start, [1], :post, '/listings/markets/start/1'],
      [:update, [1], :put, '/listings/markets/1'],
      [:verify, [1], :post, '/listings/markets/verify/1']
    ],
    'WmsClient::Listing::Market::Directory' => [
      [:create, [], :post, '/listings/markets/directories'],
      [:destroy, [1], :delete, '/listings/markets/directories/1'],
      [:find, [1], :get, '/listings/markets/directories/1'],
      [:update, [1], :put, '/listings/markets/directories/1']
    ],
    'WmsClient::Listing::Market::History' => [
      [:end, [1], :delete, '/listings/markets/histories/end/1'],
      [:find, [1], :get, '/listings/markets/histories/1'],
      [:list, [], :get, '/listings/markets/histories'],
      [:relist, [1], :post, '/listings/markets/histories/relist/1'],
      [:update, [1], :put, '/listings/markets/histories/update/1'],
      [:update_many, [], :put, '/listings/markets/histories/update']
    ],
    'WmsClient::Listing::Market::Info' => [
      [:list, [], :get, '/listings/markets/infos']
    ],
    'WmsClient::Listing::Market::Text' => [
      [:create, [], :post, '/listings/markets/texts'],
      [:destroy, [1], :delete, '/listings/markets/texts/1'],
      [:find, [1], :get, '/listings/markets/texts/1'],
      [:list, [], :get, '/listings/markets/texts'],
      [:update, [1], :put, '/listings/markets/texts/1']
    ],
    'WmsClient::Listing::OptionTemplate' => [
      [:create, [], :post, '/listings/option_templates'],
      [:destroy, [1], :delete, '/listings/option_templates/1'],
      [:find, [1], :get, '/listings/option_templates/1'],
      [:preview, [], :get, '/listings/option_templates/preview'],
      [:update, [1], :put, '/listings/option_templates/1']
    ],
    'WmsClient::Listing::ShippingProfile' => [
      [:find, [1], :get, '/listings/shipping_profiles/1'],
      [:list, [], :get, '/listings/shipping_profiles']
    ],
    'WmsClient::Listing::StockDependenceType' => [
      [:find, [1], :get, '/listings/types/1'],
      [:list, [], :get, '/listings/types']
    ],
    'WmsClient::Listing::Type' => [
      [:find, [1], :get, '/listings/types/1'],
      [:list, [], :get, '/listings/types']
    ],
    'WmsClient::Market::Credentials' => [
      [:create, [], :post, '/markets/credentials'],
      [:destroy, [1], :delete, '/markets/credentials/1'],
      [:find, [1], :get, '/markets/credentials/1'],
      [:list, [], :get, '/markets/credentials'],
      [:update, [1], :put, '/markets/credentials/1']
    ],
    'WmsClient::Market::Ebay::Authentication' => [
      [:find_login_url, [], :get, '/markets/ebay/auth/login'],
      [:refrest_token, [], :put, '/markets/ebay/auth/refresh-token']
    ],
    'WmsClient::Market::Ebay::PartsFitment' => [
      [:create, [], :post, '/markets/ebay/parts-fitments'],
      [:destroy, [1], :delete, '/markets/ebay/parts-fitments/1'],
      [:find, [1], :get, '/markets/ebay/parts-fitments/1'],
      [:list, [], :get, '/markets/ebay/parts-fitments'],
      [:search, [], :get, '/markets/ebay/parts-fitments/search'],
      [:update, [1], :put, '/markets/ebay/parts-fitments/1']
    ],
    'WmsClient::Market::Ebay::ShopCategory' => [
      [:list, [], :get, '/markets/ebay/shop_categories']
    ],
    'WmsClient::Order' => [
      [:create, [], :post, '/orders'],
      [:destroy, [1], :delete, '/orders/1'],
      [:find, [1], :get, '/orders/1'],
      [:list, [], :get, '/orders'],
      [:list_contacts_orders, [1], :get, '/orders/contacts/1'],
      [:list_package_numbers, [1], :get, '/orders/1/packagenumbers'],
      [:update, [1], :put, '/orders/1']
    ],
    'WmsClient::Order::ContactWish' => [
      [:find, [1], :get, '/orders/1/contactWish']
    ],
    'WmsClient::Order::CouponCode' => [
      [:update, [1, 'SOMECOUPON'], :post, '/orders/1/coupons/SOMECOUPON']
    ],
    'WmsClient::Order::CouponCode::Contact' => [
      [:update, [1], :post, '/orders/coupons/codes/contacts/1']
    ],
    'WmsClient::Order::CouponCode::Validation' => [
      [:update, ['SOMECOUPON'], :post, '/orders/coupons/codes/SOMECOUPON']
    ],
    'WmsClient::Order::Currency' => [
      [:find, ['EUR'], :get, '/orders/currencies/EUR'],
      [:find_countries, ['EUR'], :get, '/orders/currencies/EUR/countries'],
      [:find_currency, [1], :get, '/orders/currencies/countries/1'],
      [:list, [], :get, '/orders/currencies']
    ],
    'WmsClient::Order::Date' => [
      [:find, [1, 2], :get, '/orders/1/dates/2'],
      [:find_date_type_name, [1, 'en'], :get, '/orders/dates/types/1/names/en'],
      [:list, [1], :get, '/orders/1/dates'],
      [:list_date_type_names, [1], :get, '/orders/dates/types/1/names']
    ],
    'WmsClient::Order::Item' => [
      [:destroy, [1, 2], :delete, '/orders/1/items/2', NO_PAYLOAD]
    ],
    'WmsClient::Order::Item::SerialNumber' => [
      [:find, [1, 2], :get, '/orders/1/items/2/serialNumbers'],
      [:list, [1], :get, '/orders/1/items/serialNumbers']
    ],
    'WmsClient::Order::Referrer' => [
      [:create, [1], :post, '/orders/referrers/1'],
      [:list, [], :get, '/orders/referrers']
    ],
    'WmsClient::Order::Shipping::Country' => [
      [:list, [], :get, '/orders/shipping/countries']
    ],
    'WmsClient::Order::Shipping::Information' => [
      [:create, [], :post, '/orders/shipping/shipping_information'],
      [:destroy, [1], :delete, '/orders/1/shipping/shipping_information'],
      [:list, [1], :get, '/orders/1/shipping/shipping_information'],
      [:update_data, [1], :put, '/orders/1/shipping/shipping_information/additional_data'],
      [:update_status, [1], :put, '/orders/1/shipping/shipping_information/status']
    ],
    'WmsClient::Order::Shipping::Package' => [
      [:create, [1], :post, '/orders/1/shipping/packages'],
      [:destroy, [1, 2], :delete, '/orders/1/shipping/packages/2'],
      [:destroy_all, [1], :delete, '/orders/1/shipping/packages'],
      [:find, [1, 2], :get, '/orders/1/shipping/packages/2'],
      [:list, [1], :get, '/orders/1/shipping/packages'],
      [:update, [1, 2], :put, '/orders/1/shipping/packages/2']
    ],
    'WmsClient::Order::Shipping::Profile' => [
      [:find, [1], :get, '/orders/shipping/presets/1'],
      [:list, [], :get, '/orders/shipping/presets']
    ],
    'WmsClient::Order::Shipping::ServiceProvider' => [
      [:find, [1], :get, '/orders/shipping/shipping_service_providers/1'],
      [:list, [], :get, '/orders/shipping/shipping_service_providers']
    ],
    'WmsClient::Order::StatusHistory' => [
      [:find, [1], :get, '/orders/1/status-history'],
      [:list, [], :get, '/orders/status-history']
    ],
    'WmsClient::OrderSummary' => [
      [:create, [], :post, '/order_summaries'],
      [:destroy, [1], :delete, '/order_summaries/1'],
      [:find, [1], :get, '/order_summaries/1'],
      [:find_by_address, [1], :get, '/order_summaries/orders/1'],
      [:find_by_contact, [1], :get, '/order_summaries/contacts/1'],
      [:list, [], :get, '/order_summaries'],
      [:update, [1], :put, '/order_summaries/1']
    ],
    'WmsClient::Payment' => [
      [:find, [1], :get, '/payments/1'],
      [:list, [], :get, '/payments'],
      [:list_by_entry_date, [], :get, '/payments/entrydate'],
      [:list_by_import_date, [], :get, '/payments/importdate'],
      [:update, [1], :put, '/payments/1']
    ],
    'WmsClient::Payment::Contact' => [
      [:create, [1, 2], :post, '/payment/1/contact/2'],
      [:destroy, [1], :delete, '/payment/1/contact']
    ],
    'WmsClient::Payment::Method' => [
      [:create, [], :post, '/payments/methods'],
      [:create_ebics_account, [], :post, '/payments/methods/ebics'],
      [:find, [1], :get, '/payments/methods/1'],
      [:find_by_plugin_key, [1], :get, '/payments/methods/1'],
      [:list, [], :get, '/payments/methods'],
      [:list_ebics_accounts, [], :get, '/payments/methods/ebics'],
      [:update, [], :put, '/payments/methods']
    ],
    'WmsClient::Payment::MethodName' => [
      [:list, [], :get, '/payments/methodNames'],
      [:list_for_payment_method, [1], :get, '/payments/methodNames/1'],
      [:list_for_payment_method_by_lang, [1, 'en'], :get, '/payments/methodNames/1/en']
    ],
    'WmsClient::Payment::Order' => [
      [:create, [1, 2], :post, '/payment/1/order/2'],
      [:destroy, [1], :delete, '/payment/1/order'],
      [:list, [1], :get, '/payments/orders/1']
    ],
    'WmsClient::Payment::Property' => [
      [:create, [], :post, '/payments/properties'],
      [:find, [1], :get, '/payments/properties/1'],
      [:list, [], :get, '/payments/properties'],
      [:list_by_payment_id, [1], :get, '/payments/1/properties'],
      [:list_by_type_and_value, [1, 2], :get, '/payments/property/1/2'],
      [:update, [], :put, '/payments/properties']
    ],
    'WmsClient::Payment::Property::Type' => [
      [:create, [], :post, '/payments/properties/types'],
      [:find, [1], :get, '/payments/properties/types/1'],
      [:list, [], :get, '/payments/properties/types'],
      [:update, [], :put, '/payments/properties/types']
    ],
    'WmsClient::Payment::Property::Type::Name' => [
      [:create, [], :post, '/payments/properties/types/names'],
      [:find, [1], :get, '/payments/properties/types/names/1'],
      [:list, ['en'], :get, '/payments/properties/types/names/en'],
      [:update, [], :put, '/payments/properties/types/names']
    ],
    'WmsClient::Payment::Status' => [
      [:find, [1], :get, '/payments/status/1']
    ],
    'WmsClient::Payment::Transaction' => [
      [:find, [1], :get, '/payments/transactions/1']
    ],
    'WmsClient::Rest::Pim::Variations' => [
      [:update, [], :put, '/pim/variations', []]
    ],
    'WmsClient::SalesPrice::Account' => [
      [:activate, [1], :post, '/items/sales_prices/1/accounts'],
      [:deactivate, [1, 2, 3], :delete, '/items/sales_prices/1/accounts/2/3', NO_PAYLOAD],
      [:list, [1], :get, '/items/sales_prices/1/accounts']
    ],
    'WmsClient::SalesPrice::Country' => [
      [:activate, [1], :post, '/items/sales_prices/1/countries'],
      [:deactivate, [1, 2], :delete, '/items/sales_prices/1/countries/2', NO_PAYLOAD],
      [:list, [1], :get, '/items/sales_prices/1/countries']
    ],
    'WmsClient::SalesPrice::Currency' => [
      [:activate, [1], :post, '/items/sales_prices/1/currencies'],
      [:deactivate, [1, 'EUR'], :delete, '/items/sales_prices/1/currencies/EUR', NO_PAYLOAD],
      [:list, [1], :get, '/items/sales_prices/1/currencies']
    ],
    'WmsClient::SalesPrice::CustomerClass' => [
      [:activate, [1], :post, '/items/sales_prices/1/customer_classes'],
      [:deactivate, [1, 2], :delete, '/items/sales_prices/1/customer_classes/2', NO_PAYLOAD],
      [:list, [1], :get, '/items/sales_prices/1/customer_classes']
    ],
    'WmsClient::SalesPrice::Name' => [
      [:create, [1], :post, '/items/sales_prices/1/names'],
      [:destroy, [1, 'en'], :delete, '/items/sales_prices/1/names/en', NO_PAYLOAD],
      [:list, [1], :get, '/items/sales_prices/1/names'],
      [:list_by_lang, [1, 'en'], :get, '/items/sales_prices/1/names/en'],
      [:update, [1, 'en'], :post, '/items/sales_prices/1/names/en']
    ],
    'WmsClient::SalesPrice::OnlineStore' => [
      [:activate, [1], :post, '/items/sales_prices/1/online_stores'],
      [:deactivate, [1, 2], :delete, '/items/sales_prices/1/online_stores/2', NO_PAYLOAD],
      [:list, [1], :get, '/items/sales_prices/1/online_stores']
    ],
    'WmsClient::SalesPrice::Referrer' => [
      [:activate, [1], :post, '/items/sales_prices/1/referrers'],
      [:deactivate, [1, 2], :delete, '/items/sales_prices/1/referrers/2', NO_PAYLOAD],
      [:list, [1], :get, '/items/sales_prices/1/referrers']
    ],
    'WmsClient::Stock' => [
      [:list, [], :get, '/stockmanagement/stock'],
      [:list_by_type, [1], :get, '/stockmanagement/stock/types/1'],
      [:redistribute, [], :put, '/stockmanagement/stock/redistribute']
    ],
    'WmsClient::Ticket' => [
      [:add_message, [1], :post, '/tickets/1'],
      [:create, [], :post, '/tickets'],
      [:list, [], :get, '/tickets'],
      [:update, [1], :put, '/tickets/1']
    ],
    'WmsClient::V2::Item::Property' => [
      [:create, [], :post, '/v2/properties'],
      [:destroy, [1], :delete, '/v2/properties/1', NO_PAYLOAD],
      [:find, [1], :get, '/v2/properties/1'],
      [:list, [], :get, '/v2/properties'],
      [:update, [1], :put, '/v2/properties/1']
    ],
    'WmsClient::V2::Item::Property::Name' => [
      [:create, [], :post, '/v2/properties/names'],
      [:destroy, [1], :delete, '/v2/properties/names/1', NO_PAYLOAD],
      [:find, [1], :get, '/v2/properties/names/1'],
      [:update, [1], :put, '/v2/properties/names/1']
    ],
    'WmsClient::V2::Item::PropertyGroup' => [
      [:create, [], :post, '/v2/properties/groups'],
      [:destroy, [1], :delete, '/v2/properties/groups/1', NO_PAYLOAD],
      [:find, [1], :get, '/v2/properties/groups/1'],
      [:list, [], :get, '/v2/properties/groups'],
      [:update, [1], :put, '/v2/properties/groups/1']
    ],
    'WmsClient::V2::Item::PropertyGroup::Name' => [
      [:create, [], :post, '/v2/properties/groups/names'],
      [:destroy, [1], :delete, '/v2/properties/groups/names/1', NO_PAYLOAD],
      [:find, [1], :get, '/v2/properties/groups/names/1'],
      [:update, [1], :put, '/v2/properties/groups/names/1']
    ],
    'WmsClient::Warehouse::Location' => [
      [:list, [1], :get, '/warehouses/1/locations']
    ],
    'WmsClient::Warehouse::Location::Dimension' => [
      [:list, [1], :get, '/warehouses/1/locations/dimensions']
    ],
    'WmsClient::Warehouse::Location::Level' => [
      [:list, [1], :get, '/warehouses/1/locations/levels']
    ],
    'WmsClient::Warehouse::Management' => [
      [:find_location, [1, 2], :get, '/stockmanagement/warehouses/1/management/storageLocations/2'],
      [:find_racks, [1, 2], :get, '/stockmanagement/warehouses/1/management/racks/2'],
      [:list_locations, [1], :get, '/stockmanagement/warehouses/1/management/storageLocations'],
      [:list_racks, [1], :get, '/stockmanagement/warehouses/1/management/racks']
    ],
    'WmsClient::Warehouse::Stock' => [
      [:book_incoming, [1], :put, '/stockmanagement/warehouses/1/stock/bookIncomingItems'],
      [:correction, [1], :put, '/stockmanagement/warehouses/1/stock/correction'],
      [:list, [1], :get, '/stockmanagement/warehouses/1/stock'],
      [:list_by_location, [1], :get, '/stockmanagement/warehouses/1/stock/storageLocations'],
      [:list_movements, [1], :get, '/stockmanagement/warehouses/1/stock/movements']
    ],
    'WmsClient::Webstore' => [
      [:list, [], :get, '/webstores']
    ]
  }.freeze

  # WmsClient::Concerns::RestRoutes gives a module the five boilerplate routes
  # of its base_path, so they are not visible on the module itself.
  FROM_REST_ROUTES = {
    'WmsClient::Warehouse' => [
      # #update and #destroy are dropped with skip_rest_routes
      [:create, [], :post, '/stockmanagement/warehouses'],
      [:list, [], :get, '/stockmanagement/warehouses'],
      [:find, [1], :get, '/stockmanagement/warehouses/1']
    ],
    'WmsClient::Warehouse::Location' => [
      [:create, [], :post, '/warehouses/locations'],
      [:find, [1], :get, '/warehouses/locations/1'],
      [:update, [1], :put, '/warehouses/locations/1'],
      [:destroy, [1], :delete, '/warehouses/locations/1']
    ],
    'WmsClient::Warehouse::Location::Dimension' => [
      [:create, [], :post, '/warehouses/locations/dimensions'],
      [:find, [1], :get, '/warehouses/locations/dimensions/1'],
      [:update, [1], :put, '/warehouses/locations/dimensions/1'],
      [:destroy, [1], :delete, '/warehouses/locations/dimensions/1']
    ],
    'WmsClient::Warehouse::Location::Level' => [
      [:create, [], :post, '/warehouses/locations/levels'],
      [:find, [1], :get, '/warehouses/locations/levels/1'],
      [:update, [1], :put, '/warehouses/locations/levels/1'],
      [:destroy, [1], :delete, '/warehouses/locations/levels/1']
    ]
  }.freeze

  # The bulk delete endpoints go through #request directly, because Faraday
  # treats the second argument of #delete as query parameters.
  BULK_DELETES = {
    'WmsClient::Rest::Pim::Variations::Markets' => '/pim/variations/markets',
    'WmsClient::Rest::Pim::Variations::Properties' => '/pim/variations/properties',
    'WmsClient::Rest::Pim::Variations::SalesPrices' => '/pim/variations/sales_prices'
  }.freeze

  # Modules that can send a request because they include WmsClient::Request,
  # but that declare no route of their own. The four Order ones are placeholders:
  # they list the endpoints of the PlentyMarkets API in comments and nothing else.
  NAMESPACES = [
    'WmsClient::Market',
    'WmsClient::Order::Item::Date',
    'WmsClient::Order::Item::Property',
    'WmsClient::Order::Property',
    'WmsClient::Order::Shipping'
  ].freeze
end
