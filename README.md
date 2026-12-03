# WmsClient

Ruby client for the Buddy WMS REST API.

The WMS answers the Plentymarkets REST API exactly the same way (same routes, payloads,
responses and login), so this gem is a namespaced copy of
[plenty_client](https://github.com/BuddyandSelly/plenty_client) (`PlentyClient` is `WmsClient`).
`PlentyClient::Config` is global per process, so an app that talks to Plenty and to the WMS at
the same time needs this separate namespace.

The one difference: plenty_client builds the base URL as `scheme://host/rest` and drops the
port. `WmsClient` keeps a non-default port, so `http://localhost:3040` works in development.

## Additions to plenty_client

### `WmsClient.with_headers`

While Plenty is still the truth, apps send each Plenty call to the WMS as well, often from a background job
that retries. Give every such call a key that stays the same across retries, and the WMS books it once:

```ruby
WmsClient.with_headers('Idempotency-Key' => "buddy-transfer-#{transfer.id}") do
  WmsClient::Item::Variation::Stock.update_redistributions(item_id, variation_id, body)
end
```

The headers apply to every request made inside the block, on the current thread only.

### Mirroring Plenty calls through Temporal

While Plenty is still the truth, Buddy, storage_service and packing send each stock call that Plenty accepted to
the WMS as well: the same endpoint, method and arguments. The WMS is strict like Plenty and refuses a booking its
own stock can't cover. A call that overtook an earlier one (a move that arrives before its booking-in) therefore has
to wait for it. `WmsClient::Mirror` hands each call to a self-hosted [Temporal](https://temporal.io), which retries
it until it goes through.

Mirror needs the `temporalio` gem and Ruby >= 3.3. The gem doesn't depend on it, so an app that mirrors adds it:

```ruby
gem 'temporalio'
gem 'wms_client', github: 'BuddyandSelly/wms_client'
```

Nothing of Temporal is loaded until it is needed. `configure` and a disabled `start` load none of it, and `start`
loads only its client. Only `run_worker` loads the worker.

#### In the apps

An initializer, the same in every process of the app:

```ruby
# config/initializers/wms_mirror.rb
WmsClient::Mirror.configure(
  enabled: ENV.fetch('WMS_MIRROR_ENABLED', 'false'), # true, or 'true', '1', 'yes', 'on'
  address: ENV.fetch('TEMPORAL_ADDRESS', 'localhost:7233'),
  namespace: ENV.fetch('TEMPORAL_NAMESPACE', 'default'), # one per environment
  task_queue: ENV.fetch('WMS_MIRROR_TASK_QUEUE', 'wms-mirror'), # shared by every app
  source: 'buddy', # the app: sent with its calls as X-Mirror-Source
  logger: Rails.logger,
  on_error: ->(error, call) { Rails.error.report(error, context: { wms_mirror_call: call }) }
)
```

Right after Plenty accepted a call, the same call:

```ruby
PlentyClient::Item::Variation::Stock.update_redistributions(item_id, variation_id, body)
WmsClient::Mirror.start(PlentyClient::Item::Variation::Stock, :update_redistributions, item_id, variation_id, body)
```

- `start` takes the PlentyClient module, the WmsClient one or its name (`'Item::Variation::Stock'`). It returns the
  id of the workflow that runs the call, or nil when the mirror is disabled or the call couldn't be handed to
  Temporal.
- `start` never raises. A call it can't hand over goes to `on_error` and to the log:
  - an unknown endpoint or method;
  - Temporal down or slow (it waits at most 3 s);
  - a missing `temporalio` gem.
- After Temporal failed, `start` skips Temporal for `breaker_seconds:` (30 by default). It hands each call straight
  to `on_error` as `WmsClient::Mirror::Unavailable`, so a request with several stock writes doesn't wait 3 s for
  each.
- `start` notes the moment it is called as the call's `booked_at`, and the WMS books the call then, however late
  it arrives.
- `start` needs none of `WmsClient::Config`'s REST settings. It connects to Temporal on first use, in each process
  (Puma forks its workers after boot).
- Pass the body as a Hash (a variable or in braces), as Plenty got it. A `sequence:` keyword puts the call into
  another sequence (see below).
- The arguments go to Temporal as JSON, the way the app's JSON sends them to Plenty: symbol keys arrive as strings,
  and a `BigDecimal` as `"12.5"`. That changes nothing, since the body becomes JSON anyway.

A raw call, such as one the phone app made and buddy-wms's intake received, goes in with its own key and booking
time:

```ruby
WmsClient::Mirror.start_http('PUT', '/rest/items/1/variations/5/stock/redistribute', body,
                             source: 'bns-wms-app', booked_at: '2026-12-02T11:00:00.000Z', key: request_key)
```

The path may start with `/rest` or not. `booked_at` is a `Time` or an ISO 8601 string. Only writes are mirrored:
POST, PUT, PATCH and DELETE.

#### The worker (buddy-wms only)

The worker makes the calls to the WMS, so it runs where `WmsClient::Config` reaches the WMS's REST API:

```ruby
# bin/wms_mirror_worker
require_relative '../config/environment'

WmsClient::Mirror.run_worker
```

- It runs until SIGINT or SIGTERM.
- Disabled, it only logs "WMS mirror disabled" and waits for them, so its deployment can exist where Temporal
  doesn't (yet).
- While Temporal can't be reached, it tries again, waiting up to a minute between tries.

#### What happens to a call

- **One order per variation, across all apps.** The calls of a variation run strictly one after another, in the
  order they were started, in one workflow: `wms-mirror-variation-<id>`.
  - The variation is the one in the path (`Item::Variation::Stock`'s second argument, or a raw call's
    `/items/<id>/variations/<id>/...`), else the `variationId` of the body or of its entries (`incomingItems`,
    `corrections`, `redistributions`).
  - Calls of several variations, or of none, share `wms-mirror-misc`. `sequence:` names another one
    (`wms-mirror-<sequence>`).
  - The order matters because a correction sets an absolute quantity: two that swap places leave the wrong one.
- **The same headers on every attempt**, so a retry books once and at the right time:
  - `Idempotency-Key` and `X-Request-ID`: the call's key, a UUID that `start` makes (`start_http` takes it);
  - `X-Booked-At`: the moment it was booked in Plenty;
  - `X-Mirror-Source`: the app it came from.
- **Retries.** Each attempt may take 60 s. Temporal tries again after 1 s, then twice as long each time, up to every
  10 minutes, for at most 3 days:

  | The WMS answers | The call |
  | --- | --- |
  | a network error, a timeout, a 5xx, 401, 408 or 429 | is tried again (after a 401 it logs in again) |
  | a 500 with Plenty's "Quantity too small …" (the stock to move isn't there yet) | waits as `WmsClient::Mirror::StockTooSmall` and is tried again |
  | any other 4xx (a validation error, a 404 for a route the WMS doesn't serve) | is refused for good, as `WmsClient::Mirror::Rejected` |

- **A call that fails for good doesn't block the ones behind it.** That is a Rejected call, or one still failing
  after the 3 days (`WmsClient::Mirror::Expired`):
  - the worker hands it to `on_error`;
  - the sequence keeps it in its `failed_calls` query, with its error and when it failed;
  - the next call runs.

  Fix the stock in the WMS by hand, or mirror the call again.
- A sequence completes when no call came for 10 minutes, with its failed calls as its result. It continues as new
  after 200 calls, to keep its history short. Its memo shows the call it is on.
- Don't cancel a sequence: the calls still queued in it go with it.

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
[.ruby-version](.ruby-version) and supports Ruby >= 3.2 (`WmsClient::Mirror` needs 3.3).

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

The Mirror specs run the workflow on Temporal's time-skipping test server, which the `temporalio` gem
downloads on their first run, and check the arguments against ActiveSupport's JSON, as the apps send it.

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

