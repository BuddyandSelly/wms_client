# WmsClient

Ruby client for the Buddy WMS REST API.

The WMS answers the Plentymarkets REST API exactly the same way (same routes, payloads,
responses and login), so this gem is a namespaced copy of
[plenty_client](https://github.com/BuddyandSelly/plenty_client) (`PlentyClient` is `WmsClient`).
`PlentyClient::Config` is global per process, so an app that talks to Plenty and to the WMS at
the same time needs this separate namespace.

The one difference: plenty_client builds the base URL as `scheme://host/rest` and drops the
port. `WmsClient` keeps a non-default port, so `http://localhost:3040` works in development.

## The one addition: `WmsClient.with_headers`

While Plenty is still the truth, apps send each Plenty call to the WMS as well, often from a background job
that retries. Give every such call a key that stays the same across retries, and the WMS books it once:

```ruby
WmsClient.with_headers('Idempotency-Key' => "buddy-transfer-#{transfer.id}") do
  WmsClient::Item::Variation::Stock.update_redistributions(item_id, variation_id, body)
end
```

The headers apply to every request made inside the block, on the current thread only.

## Installation

```ruby
gem 'wms_client', github: 'BuddyandSelly/wms_client'
```

## Configuration

```ruby
WmsClient::Config.site_url     = 'http://localhost:3040'
WmsClient::Config.api_user     = 'myusername'
WmsClient::Config.api_password = 'mypassword'
WmsClient::Config.log          = true || false
WmsClient::Config.plenty_id    = 111111
```

# Calls
Note:
  - required parameters need to be passed in, otherwise you will receive an WmsClient::ResponseError
  - This Client handles no validation, it is only a gateway to the API

Once you are set up you can use the client like so:  

```ruby
WmsClient::Item.find(103)
WmsClient::Item::Variation.find(103, 105)

WmsClient::Item.list
WmsClient::Item::Variation.list

WmsClient::Item.create(parameters)

WmsClient::Item::Variation.update(103, update_parameters)

WmsClient::Item::Variation.destroy(103, 105)

# Use blocks to iterate in batches
WmsClient::Item.list do |item|
  puts item
end

# You can set optional headers after the required parameters of each request
WmsClient::Item::Variation.list(103, { 'itemsPerPage' => 1, 'page' => 4 }) do |item|
  puts item
end
```

### Warnings
There is a difference in the get method with and without a block.
The Call without the block will return the complete response.  
With the block you will only receive the entries.

### Debugging
If you are not sure which required parameters to pass in simply call

```ruby
WmsClient::Item::Variation.routes
```

## Todo:

- write some specs
- clean up `wms_client/request.rb`
* create classes for
  * [`Account`](https://developers.plentymarkets.com/rest-doc/account)
  * [~~`Accounting`~~](https://developers.plentymarkets.com/rest-doc/accounting)
  * [~~`Authentication`~~](https://developers.plentymarkets.com/rest-doc/authentication)
  * [~~`Authorization`~~](https://developers.plentymarkets.com/rest-doc/authorization)
  * [~~`Basket`~~](https://developers.plentymarkets.com/rest-doc/basket)
  * [~~`Category`~~](https://developers.plentymarkets.com/rest-doc/category)
  * [`Cloud`](https://developers.plentymarkets.com/rest-doc/cloud)
  * [~~`Comment`~~](https://developers.plentymarkets.com/rest-doc/comment)
  * [~~`Document`~~](https://developers.plentymarkets.com/rest-doc/document)
  * [`Export`](https://developers.plentymarkets.com/rest-doc/export)
  * [`ExportSettings`](https://developers.plentymarkets.com/rest-doc/export_settings)
  * [~~`Item`~~](https://developers.plentymarkets.com/rest-doc/item)
  * [`LegalInformation`](https://developers.plentymarkets.com/rest-doc/legal_information)
  * [~~`Listing`~~](https://developers.plentymarkets.com/rest-doc/listing)
  * [~~`Market`~~](https://developers.plentymarkets.com/rest-doc/market)
  * [~~`Order`~~](https://developers.plentymarkets.com/rest-doc/order)
  * [~~`OrderSummary`~~](https://developers.plentymarkets.com/rest-doc/order_summary)
  * [~~`Payment`~~](https://developers.plentymarkets.com/rest-doc/payment)
  * [`Plugins`](https://developers.plentymarkets.com/rest-doc/plugins)
  * [~~`StockManagement`~~](https://developers.plentymarkets.com/rest-doc/stock_management)
  * [~~`Ticket`~~](https://developers.plentymarkets.com/rest-doc/ticket)
  * [~~`Webstore`~~](https://developers.plentymarkets.com/rest-doc/webstore)
- missing [OrderItem OrderItemDate](https://developers.plentymarkets.com/rest-doc/order_order_item_order_item_date/details#get-all-order-item-dates-for-one-order-item-by-its-order-item-id) - its just a mess
- missing [OrderProperty](https://developers.plentymarkets.com/rest-doc/order#rest-orderproperty) - its just a mess
- missing [OrderItem OrderItemProperty ](https://developers.plentymarkets.com/rest-doc/order_order_item_order_item_property/details#get-all-order-item-propertys-for-one-order-item-by-its-order-item-id) - its just a mess
- update all modules to classes and make it inherit from a base class to remove `extend WmsClient::Request` etc
- create a configure block to set authentication parameters

## Development

The gem is developed and tested against the Ruby version in
[.ruby-version](.ruby-version) and supports Ruby >= 3.2.

```bash
bundle install
bundle exec rspec    # specs, including the coverage check
bundle exec rubocop  # style
```

The specs are measured with [SimpleCov](https://github.com/simplecov-ruby/simplecov): line and
branch coverage of everything in `lib/` have to stay at 100%, and the suite fails otherwise. The
HTML report is written to `coverage/index.html`, and CI comments both percentages on every pull
request.

Most of the gem is a table of PlentyMarkets routes, so most of the suite is one too:
[spec/support/endpoint_routes.rb](spec/support/endpoint_routes.rb) lists every endpoint method with
the verb it sends and the path it builds, and
[spec/endpoint_routes_spec.rb](spec/endpoint_routes_spec.rb) calls each of them and checks it. A new
endpoint module has to be added to that table - one example there fails otherwise.

## Testing with Docker

You can test the gem endpoints in an interactive Ruby console without installing it into a project.

### Prerequisites

- [Docker](https://docs.docker.com/get-docker/) and [Docker Compose](https://docs.docker.com/compose/install/)

### Usage

Build and start the console:

```bash
docker compose run console
```

This drops you into an IRB session with `wms_client` pre-loaded. Configure your credentials and start testing:

```ruby
WmsClient::Config.site_url     = 'https://your-instance.plentymarkets.com'
WmsClient::Config.api_user     = 'your_user'
WmsClient::Config.api_password = 'your_password'

# v1 example
WmsClient::Item.list

# v2 example
WmsClient::V2::Item::PropertyGroup.list(
  'with' => 'names,options',
  'orderBy' => 'position',
  'itemsPerPage' => 25
)
```

To rebuild after making changes to the Dockerfile or gemspec:

```bash
docker compose build --no-cache
```

## Contributing

Bug reports and pull requests are welcome.
This project is intended to be a safe, welcoming space for collaboration, and contributors are expected to adhere to
the [Contributor Covenant](http://contributor-covenant.org) code of conduct.


## License

The gem is available as open source under the terms of the [MIT License](http://opensource.org/licenses/MIT).

