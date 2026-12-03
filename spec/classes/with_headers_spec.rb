# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WmsClient do
  describe '.with_headers' do
    it 'adds the headers inside the block only' do
      described_class.with_headers('Idempotency-Key' => 'key-1') do
        expect(described_class.extra_headers).to eq('Idempotency-Key' => 'key-1')
      end
      expect(described_class.extra_headers).to eq({})
    end

    it 'merges nested blocks and restores the outer headers' do
      described_class.with_headers(idempotency_key: 1) do
        described_class.with_headers('X-Request-ID' => 'r') do
          expect(described_class.extra_headers).to eq('idempotency_key' => '1', 'X-Request-ID' => 'r')
        end
        expect(described_class.extra_headers).to eq('idempotency_key' => '1')
      end
    end

    it 'restores the headers when the block raises' do
      expect { described_class.with_headers('A' => 'b') { raise 'boom' } }.to raise_error('boom')
      expect(described_class.extra_headers).to eq({})
    end

    it 'sends them with the request' do
      WmsClient::Config.site_url = 'https://wms.example'
      WmsClient::Config.access_token = 'token'
      WmsClient::Config.refresh_token = 'refresh'
      WmsClient::Config.expiry_date = Time.now + 3600
      stub = stub_request(:put, 'https://wms.example/rest/stockmanagement/warehouses/4/stock/correction')
             .with(headers: { 'Idempotency-Key' => 'key-2' })
             .to_return(status: 200, body: '{}', headers: { 'Content-Type' => 'application/json' })
      described_class.with_headers('Idempotency-Key' => 'key-2') do
        WmsClient::Warehouse::Stock.correction(4, { 'quantity' => 1 })
      end
      expect(stub).to have_been_requested
    end
  end
end
