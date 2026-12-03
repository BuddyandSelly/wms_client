# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WmsClient::Mirror::CallActivity do
  let(:environment) { Temporalio::Testing::ActivityEnvironment.new }
  let(:url) { 'https://www.example.com/rest/items/1/variations/5/stock/redistribute' }
  let(:body) do
    { 'reasonId' => 401, 'quantity' => 1, 'currentStorageLocationId' => 53857, 'currentWarehouseId' => 5,
      'newStorageLocationId' => 53859, 'newWarehouseId' => 5 }
  end
  let(:call) do
    { 'endpoint' => 'Item::Variation::Stock', 'method' => 'update_redistributions', 'args' => [1, 5, body],
      'key' => 'key-1', 'booked_at' => '2026-12-02T11:00:00.000Z', 'source' => 'storage' }
  end

  # No retries inside the client: Temporal retries the activity.
  before { configure_client(attempt_count: 0) }

  def answer(status, json)
    { status:, body: json.to_json, headers: { 'Content-Type' => 'application/json' } }
  end

  # The WMS's error answer (Rest::BaseController#render_error).
  def refusal(status, message)
    answer(status, { 'error' => { 'code' => status, 'message' => message } })
  end

  def run
    environment.run(described_class, call)
  end

  it 'makes the call with its key, the moment Plenty took it and the app it came from' do
    stub = stub_request(:put, url)
           .with(body: body.to_json, headers: { 'Idempotency-Key' => 'key-1', 'X-Request-ID' => 'key-1',
                                                'X-Booked-At' => '2026-12-02T11:00:00.000Z',
                                                'X-Mirror-Source' => 'storage' })
           .to_return(answer(200, { 'entries' => [] }))
    expect(run).to be_nil
    expect(stub).to have_been_requested
  end

  it "makes a raw call with its verb, path and body, through WmsClient's request layer" do
    call.replace('verb' => 'put', 'path' => '/items/1/variations/5/stock/redistribute', 'body' => body,
                 'key' => 'phone-key-1', 'booked_at' => '2026-12-02T10:59:00.000Z', 'source' => 'bns-wms-app')
    stub = stub_request(:put, url)
           .with(body: body.to_json,
                 headers: { 'Authorization' => "Bearer #{ConfigHelpers::ACCESS_TOKEN}",
                            'Idempotency-Key' => 'phone-key-1', 'X-Request-ID' => 'phone-key-1',
                            'X-Booked-At' => '2026-12-02T10:59:00.000Z', 'X-Mirror-Source' => 'bns-wms-app' })
           .to_return(answer(200, { 'entries' => [] }))
    expect(run).to be_nil
    expect(stub).to have_been_requested
  end

  it "waits on the WMS's shortage, in both of Plenty's words" do
    ['Quantity too small for redistribution. Enter quantity above 0.',
     'Quantity too small on warehouse location.'].each do |message|
      stub_request(:put, url).to_return(refusal(500, message))
      expect { run }.to raise_error(WmsClient::Mirror::StockTooSmall, /#{message}/) do |error|
        expect(error).to have_attributes(type: 'WmsClient::Mirror::StockTooSmall', non_retryable: false)
      end
    end
  end

  it 'leaves any other 5xx to be tried again' do
    [500, 502, 503].each do |status|
      stub_request(:put, url).to_return(refusal(status, 'The stock ledger is not open yet'))
      expect { run }.to raise_error(WmsClient::ServerError, /HTTP status: #{status}/)
    end
  end

  it 'leaves 408 and 429 to be tried again' do
    [408, 429].each do |status|
      stub_request(:put, url).to_return(refusal(status, 'Too Many Attempts.'))
      expect { run }.to raise_error(WmsClient::ClientError, /HTTP status: #{status}/)
    end
  end

  it 'logs in again on the attempt after a 401' do
    stub_request(:put, url).to_return(refusal(401, 'Unauthenticated.'))
    expect { run }.to raise_error(WmsClient::ClientError, /HTTP status: 401/)
    expect(WmsClient::Config.access_token).to be_nil
  end

  it 'leaves a network error to be tried again' do
    stub_request(:put, url).to_timeout
    expect { run }.to raise_error(Faraday::TimeoutError)
  end

  it 'refuses the call for good on any other 4xx' do
    [[400, 'The body is not valid JSON'], [404, 'The WMS does not answer PUT /rest/items/1/variations/5/stock/x.'],
     [422, 'validation error found']].each do |status, message|
      stub_request(:put, url).to_return(refusal(status, message))
      expect { run }.to raise_error(WmsClient::Mirror::Rejected, /HTTP status: #{status}: .*#{message}/) do |error|
        expect(error).to have_attributes(type: 'WmsClient::Mirror::Rejected', non_retryable: true)
      end
    end
  end

  it 'makes no call but to an endpoint of the gem' do
    call.merge!('endpoint' => 'Config', 'method' => 'site_url=', 'args' => ['https://elsewhere.example'])
    expect { run }.to raise_error(ArgumentError, 'WmsClient::Config.site_url= is no call to the WMS')
    expect(WmsClient::Config.site_url).to eq(ConfigHelpers::SITE_URL)
  end
end
