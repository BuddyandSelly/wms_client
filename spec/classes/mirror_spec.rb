# frozen_string_literal: true

require 'spec_helper'
require 'active_support'
require 'active_support/core_ext/object/json'
require 'bigdecimal'
require 'open3'

RSpec.describe WmsClient::Mirror, :temporal do
  # What start hands to Temporal: [signal, call, start options, RPC options] per call.
  let(:started) { [] }
  let(:client) do
    instance_double(Temporalio::Client).tap do |client|
      allow(client).to receive(:signal_with_start_workflow) do |signal, call, start_workflow_operation:, rpc_options:|
        started << [signal, call, start_workflow_operation.options, rpc_options]
        nil
      end
    end
  end
  let(:errors) { [] }
  let(:on_error) { ->(error, call) { errors << [error, call] } }
  let(:body) { { 'quantity' => 1, 'reasonId' => 401 } }
  let(:unavailable) { Temporalio::Error::RPCError.new('unavailable', code: 14, raw_grpc_status: nil) }
  let(:lib) { File.expand_path('../../lib', __dir__) }

  before do
    allow(Temporalio::Runtime).to receive(:new).and_return(Temporalio::Runtime.default)
    allow(Temporalio::Client).to receive(:connect).and_return(client)
  end

  def configure(**settings)
    described_class.configure(enabled: true, address: 'temporal.test:7233', namespace: 'wms', source: 'buddy',
                              on_error:, logger: Logger.new(mirror_log), **settings)
  end

  def start_correction(variation_id = 5)
    described_class.start(WmsClient::Item::Variation::Stock, :update_corrections, 1, variation_id, body)
  end

  describe '.configure' do
    it 'never connects' do
      configure
      expect(Temporalio::Client).not_to have_received(:connect)
    end

    it "takes the app's name, and the task queue every app shares unless told otherwise" do
      configure(source: :storage)
      expect(described_class).to have_attributes(source: 'storage', task_queue: 'wms-mirror', breaker_seconds: 30)
      configure(task_queue: 'wms-mirror-test')
      expect(described_class.task_queue).to eq('wms-mirror-test')
    end

    it 'reads enabled from a boolean or from an ENV string' do
      { true => true, 'true' => true, ' TRUE ' => true, '1' => true, 'yes' => true, 'on' => true,
        false => false, nil => false, 'false' => false, '0' => false, '' => false }.each do |value, enabled|
        configure(enabled: value)
        expect(described_class.enabled?).to be(enabled), "enabled: #{value.inspect}"
      end
    end

    it 'keeps the logger it has without a new one' do
      logger = Logger.new(nil)
      configure(logger:)
      configure(logger: nil)
      expect(described_class.logger).to be(logger)
    end

    # In a process of its own, as an app with the mirror off: Temporal (a native library) stays unloaded.
    it 'loads nothing of Temporal, nor does a start while disabled' do
      script = <<~RUBY
        require 'wms_client'
        WmsClient::Mirror.configure(enabled: false, address: 'temporal.test:7233', namespace: 'wms', source: 'buddy')
        WmsClient::Mirror.enabled?
        WmsClient::Mirror.start(WmsClient::Item::Variation::Stock, :update_corrections, 1, 5, { 'quantity' => 1 })
        WmsClient::Mirror.start_http('PUT', '/items/1/variations/5/stock/correction', { 'quantity' => 1 },
                                     source: 'app', booked_at: Time.now, key: 'k')
        puts $LOADED_FEATURES.grep(/temporalio/)
      RUBY
      output, status = Open3.capture2e(RbConfig.ruby, '-I', lib, '-e', script)
      expect(status).to be_success, output
      expect(output).to be_empty
    end

    it "loads Temporal's client to start, and neither the workflow nor the activities" do
      script = <<~RUBY
        require 'wms_client'
        WmsClient::Mirror.configure(enabled: true, address: '127.0.0.1:1', namespace: 'wms', source: 'buddy',
                                    logger: Logger.new(nil))
        WmsClient::Mirror.start(WmsClient::Item::Variation::Stock, :update_corrections, 1, 5, { 'quantity' => 1 })
        puts $LOADED_FEATURES.grep(%r{temporalio/client\\.rb|temporalio/worker\\.rb|wms_client/mirror/})
      RUBY
      output, status = Open3.capture2e(RbConfig.ruby, '-I', lib, '-e', script)
      expect(status).to be_success, output
      expect(output.lines.map { |line| File.basename(line.strip) }).to eq(['client.rb'])
    end
  end

  describe '.logger' do
    it 'logs to stderr unless the app sets one' do
      expect(described_class.logger).to be_a(Logger)
    end
  end

  describe '.start' do
    it 'does nothing, and never touches Temporal, while disabled' do
      configure(enabled: false)
      expect(start_correction).to be_nil
      expect(Temporalio::Client).not_to have_received(:connect)
    end

    it "queues the call in its variation's sequence and returns the sequence's workflow id" do
      configure
      allow(Time).to receive(:now).and_return(Time.utc(2026, 12, 2, 11, 0, 0.25))
      id = described_class.start(WmsClient::Item::Variation::Stock, :update_redistributions, 1, 5, body)

      expect(id).to eq('wms-mirror-variation-5')
      signal, call, options, rpc_options = started.first
      expect(signal).to eq('enqueue')
      expect(call).to eq('endpoint' => 'Item::Variation::Stock', 'method' => 'update_redistributions',
                         'args' => [1, 5, body], 'key' => call['key'], 'booked_at' => '2026-12-02T11:00:00.250Z',
                         'source' => 'buddy')
      expect(call['key']).to match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)
      expect(options).to have_attributes(
        workflow: 'WmsMirrorSequence', args: [], id: 'wms-mirror-variation-5', task_queue: 'wms-mirror',
        id_conflict_policy: Temporalio::WorkflowIDConflictPolicy::USE_EXISTING,
        memo: { 'endpoint' => 'Item::Variation::Stock', 'method' => 'update_redistributions', 'source' => 'buddy',
                'booked_at' => '2026-12-02T11:00:00.250Z' }
      )
      expect(rpc_options.timeout).to eq(3)
    end

    it "needs none of WmsClient::Config's REST settings" do
      configure
      expect(WmsClient::Config).to have_attributes(site_url: nil, api_user: nil, api_password: nil, access_token: nil)
      expect(start_correction).to eq('wms-mirror-variation-5')
    end

    it 'gives every call a key of its own' do
      configure
      2.times { start_correction }
      expect(started.map { |(_, call)| call['key'] }.uniq.size).to eq(2)
    end

    it "takes plenty_client's module, the gem's own or its name" do
      stub_const('PlentyClient::Item::Variation::Stock', Module.new)
      configure
      [PlentyClient::Item::Variation::Stock, WmsClient::Item::Variation::Stock, 'Item::Variation::Stock',
       'PlentyClient::Item::Variation::Stock', :'Item::Variation::Stock'].each do |endpoint|
        described_class.start(endpoint, 'update_corrections', 1, 5, body)
      end
      expect(started.map { |(_, call)| call.values_at('endpoint', 'method') }.uniq)
        .to eq([%w[Item::Variation::Stock update_corrections]])
    end

    describe 'the sequence of a call' do
      before { configure }

      def sequence_of(endpoint, method, *args, **options)
        described_class.start(endpoint, method, *args, **options)
      end

      it "is the path's variation for Item::Variation::Stock, the same for every app" do
        expect(sequence_of('Item::Variation::Stock', :update_incoming_items, 1, '7', body))
          .to eq('wms-mirror-variation-7')
        configure(source: 'storage', task_queue: 'wms-mirror-storage')
        expect(sequence_of('Item::Variation::Stock', :update_redistributions, 1, 7, body))
          .to eq('wms-mirror-variation-7')
      end

      it 'is the variation of the entries of a warehouse booking' do
        incoming = { 'incomingItems' => [{ 'variationId' => 7, 'quantity' => 1 }, { 'variationId' => '7' }] }
        expect(sequence_of(WmsClient::Warehouse::Stock, :book_incoming, 4, incoming)).to eq('wms-mirror-variation-7')
      end

      it 'is the variation a body names itself' do
        expect(sequence_of(WmsClient::Stock, :redistribute, { variationId: 8, quantity: 1 }))
          .to eq('wms-mirror-variation-8')
      end

      it 'is "misc" for entries of several variations' do
        redistributions = { 'redistributions' => [{ 'variationId' => 7 }, { 'variationId' => 8 }] }
        expect(sequence_of(WmsClient::Stock, :redistribute, redistributions)).to eq('wms-mirror-misc')
      end

      it 'is "misc" for a call that names no variation' do
        expect(sequence_of(WmsClient::Warehouse::Stock, :correction, 4, { 'corrections' => [] }))
          .to eq('wms-mirror-misc')
        expect(sequence_of('Item::Variation::Stock', :update_corrections, 1, nil, body)).to eq('wms-mirror-misc')
      end

      it 'is the one sequence: names' do
        expect(sequence_of('Item::Variation::Stock', :update_corrections, 1, 5, body, sequence: 'order-9'))
          .to eq('wms-mirror-order-9')
        expect(started.last[1]['args']).to eq([1, 5, body])
      end
    end

    it 'takes a body without braces as the body, not as keywords' do
      configure
      described_class.start('Item::Variation::Stock', :update_corrections, 1, 5, 'quantity' => 1, 'reason' => 300)
      described_class.start('Item::Variation::Stock', :update_corrections, 1, 5, quantity: 1)
      expect(started.map { |(_, call)| call['args'] })
        .to eq([[1, 5, { 'quantity' => 1, 'reason' => 300 }], [1, 5, { 'quantity' => 1 }]])
    end

    it 'keeps a Hash body that holds a sequence key as the body' do
      configure
      described_class.start('Item::Variation::Stock', :update_corrections, 1, 5, { sequence: 'x', quantity: 1 })
      expect(started.first[1]['args']).to eq([1, 5, { 'sequence' => 'x', 'quantity' => 1 }])
      expect(started.first[2].id).to eq('wms-mirror-variation-5')
    end

    it "hands Temporal the arguments as the app's JSON sends them to Plenty" do
      configure
      described_class.start(
        WmsClient::Warehouse::Stock, :book_incoming, 4,
        { incomingItems: [{ variationId: 7, quantity: 1, purchasePrice: BigDecimal('12.5'), reasonId: 101,
                            bestBeforeDate: Time.utc(2027, 1, 31), storageLocationId: 0, batch: nil,
                            deliveredAt: :today }] }
      )
      expect(started.first[1]['args']).to eq(
        [4, { 'incomingItems' => [{ 'variationId' => 7, 'quantity' => 1, 'purchasePrice' => '12.5', 'reasonId' => 101,
                                    'bestBeforeDate' => '2027-01-31T00:00:00.000Z', 'storageLocationId' => 0,
                                    'batch' => nil, 'deliveredAt' => 'today' }] }]
      )
    end

    describe 'when the call cannot be handed to Temporal' do
      before { configure }

      it 'hands an unknown endpoint to on_error and the log' do
        expect(described_class.start('Item::Nope', :update, 1, body)).to be_nil
        error, call = errors.first
        expect(error).to be_a(NameError)
        expect(call).to include('endpoint' => 'Item::Nope', 'method' => 'update', 'args' => [1, body],
                                'source' => 'buddy')
        expect(call['booked_at']).to match(/\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z\z/)
        expect(mirror_log.string).to include('WMS mirror: Item::Nope.update from buddy (booked at ',
                                             'failed: NameError')
      end

      it 'refuses anything but the routes of an endpoint' do
        [['Item::Variation::Stock', :put], ['Item::Variation::Stock', :build_endpoint], ['Config', :site_url=],
         ['Mirror', :configure]].each do |endpoint, method|
          expect(described_class.start(endpoint, method, '/x')).to be_nil
        end
        expect(errors.map { |(error, _)| error.message }).to eq(
          ['WmsClient::Item::Variation::Stock.put is no call to the WMS',
           'WmsClient::Item::Variation::Stock.build_endpoint is no call to the WMS',
           'WmsClient::Config.site_url= is no call to the WMS', 'WmsClient::Mirror.configure is no call to the WMS']
        )
        expect(started).to be_empty
      end

      it 'hands an error of Temporal to on_error with the call' do
        allow(client).to receive(:signal_with_start_workflow).and_raise(unavailable)
        expect(start_correction).to be_nil
        error, call = errors.first
        expect(error).to be(unavailable)
        expect(call).to include('endpoint' => 'Item::Variation::Stock', 'args' => [1, 5, body], 'key' => String)
      end

      it 'gives up on a Temporal that does not answer in time' do
        stub_const('WmsClient::Mirror::START_TIMEOUT', 0.1)
        allow(client).to receive(:signal_with_start_workflow) { sleep 5 }
        expect(start_correction).to be_nil
        expect(errors.first.first).to be_a(Timeout::Error)
        expect(errors.first.first.message).to eq("Temporal at temporal.test:7233 didn't answer in 0.1 s")
      end

      it 'hands a missing temporalio gem to on_error' do
        allow(described_class).to receive(:client).and_raise(LoadError, 'cannot load such file -- temporalio/client')
        expect(start_correction).to be_nil
        expect(errors.first.first).to be_a(LoadError)
      end

      it 'only logs without an on_error' do
        configure(on_error: nil)
        expect(described_class.start('Item::Nope', :update)).to be_nil
        expect(mirror_log.string).to include('failed: NameError')
      end

      it 'logs an on_error that raises' do
        configure(on_error: ->(*) { raise 'reporting is down' })
        expect(described_class.start('Item::Nope', :update)).to be_nil
        expect(mirror_log.string).to include('on_error raised RuntimeError: reporting is down')
      end
    end

    describe 'after Temporal failed' do
      it 'hands the calls to on_error without trying Temporal for breaker_seconds, then tries it again' do
        configure(breaker_seconds: 0.2)
        allow(client).to receive(:signal_with_start_workflow).and_raise(unavailable)
        2.times { expect(start_correction).to be_nil }
        expect(client).to have_received(:signal_with_start_workflow).once
        error, call = errors.last
        expect(error).to be_a(described_class::Unavailable)
        expect(error.message).to eq('Temporal at temporal.test:7233 failed less than 0.2 s ago ' \
                                    '(Temporalio::Error::RPCError: unavailable)')
        expect(call).to include('endpoint' => 'Item::Variation::Stock', 'key' => String)

        sleep 0.25
        allow(client).to receive(:signal_with_start_workflow).and_return(nil)
        expect(start_correction).to eq('wms-mirror-variation-5')
      end

      it 'only skips it for failures of Temporal' do
        configure
        described_class.start('Item::Nope', :update)
        expect(start_correction).to eq('wms-mirror-variation-5')
      end

      it 'tries it every time with breaker_seconds 0' do
        configure(breaker_seconds: 0)
        allow(client).to receive(:signal_with_start_workflow).and_raise(unavailable)
        2.times { start_correction }
        expect(client).to have_received(:signal_with_start_workflow).twice
      end

      it 'tries it again after configure' do
        configure
        allow(client).to receive(:signal_with_start_workflow).and_raise(unavailable)
        start_correction
        configure
        start_correction
        expect(client).to have_received(:signal_with_start_workflow).twice
      end
    end

    describe "Temporal's client" do
      before { configure }

      it 'connects lazily, once per process, with a short retry' do
        2.times { start_correction }
        expect(Temporalio::Client).to have_received(:connect).once.with(
          'temporal.test:7233', 'wms',
          lazy_connect: true, logger: described_class.logger, runtime: Temporalio::Runtime.default,
          rpc_retry: Temporalio::Client::Connection::RPCRetryOptions.new(max_elapsed_time: 3)
        )
      end

      it 'connects again, on a runtime of its own, in a forked process, and keeps what it inherited' do
        start_correction
        allow(Process).to receive(:pid).and_return(Process.pid + 1)
        start_correction
        expect(Temporalio::Client).to have_received(:connect).twice
        expect(Temporalio::Runtime).to have_received(:new).twice
        expect(described_class::INHERITED).to eq([client, Temporalio::Runtime.default])
      end

      it 'connects again after configure, on the same runtime' do
        start_correction
        configure
        start_correction
        expect(Temporalio::Client).to have_received(:connect).twice
        expect(Temporalio::Runtime).to have_received(:new).once
      end
    end
  end

  describe '.start_http' do
    let(:path) { '/rest/items/1/variations/5/stock/redistribute' }

    def start_http(verb: 'PUT', path: self.path, body: self.body, booked_at: '2026-12-02T12:00:00.5+01:00',
                   key: 'phone-key-1')
      described_class.start_http(verb, path, body, source: 'bns-wms-app', booked_at:, key:)
    end

    it 'does nothing while disabled' do
      configure(enabled: false)
      expect(start_http).to be_nil
      expect(Temporalio::Client).not_to have_received(:connect)
    end

    it "queues a raw call, under its own key and booking time, in its path's variation's sequence" do
      configure
      expect(start_http).to eq('wms-mirror-variation-5')
      signal, call, options = started.first
      expect(signal).to eq('enqueue')
      expect(call).to eq('verb' => 'put', 'path' => '/items/1/variations/5/stock/redistribute', 'body' => body,
                         'key' => 'phone-key-1', 'booked_at' => '2026-12-02T11:00:00.500Z', 'source' => 'bns-wms-app')
      expect(options).to have_attributes(
        workflow: 'WmsMirrorSequence', id: 'wms-mirror-variation-5', task_queue: 'wms-mirror',
        memo: { 'verb' => 'put', 'path' => '/items/1/variations/5/stock/redistribute', 'source' => 'bns-wms-app',
                'booked_at' => '2026-12-02T11:00:00.500Z' }
      )
    end

    it "shares the sequence of start's calls for the variation" do
      configure
      expect([start_correction, start_http(path: 'items/1/variations/5/stock/correction')])
        .to eq(%w[wms-mirror-variation-5 wms-mirror-variation-5])
      expect(started.last[1]['path']).to eq('/items/1/variations/5/stock/correction')
    end

    it 'takes the booking time as a Time, and the body as JSON sends it' do
      configure
      start_http(booked_at: Time.new(2026, 12, 2, 12, 0, 0, '+01:00'), body: { quantity: BigDecimal('1.5') })
      expect(started.first[1]).to include('booked_at' => '2026-12-02T11:00:00.000Z', 'body' => { 'quantity' => '1.5' })
    end

    it "is in the sequence of the variation its body's entries name, or in misc" do
      configure
      incoming = { 'incomingItems' => [{ 'variationId' => 7, 'quantity' => 1 }] }
      expect(start_http(path: '/stockmanagement/warehouses/1/stock/bookIncomingItems', body: incoming))
        .to eq('wms-mirror-variation-7')
      redistributions = [{ 'variationId' => 7 }, { 'variationId' => 8 }]
      expect(start_http(path: '/stockmanagement/stock/redistribute', body: redistributions)).to eq('wms-mirror-misc')
    end

    it 'hands a call it cannot mirror to on_error and the log' do
      configure
      expect(start_http(verb: :get)).to be_nil
      expect(start_http(key: ' '.strip)).to be_nil
      expect(start_http(booked_at: 'yesterday')).to be_nil
      expect(errors.map { |(error, _)| [error.class, error.message] }).to eq(
        [[ArgumentError, 'GET is no write to mirror'], [ArgumentError, 'A mirrored call needs a key'],
         [ArgumentError, 'invalid xmlschema format: "yesterday"']]
      )
      expect(errors.first.last).to eq('verb' => 'get', 'path' => path, 'body' => body, 'source' => 'bns-wms-app',
                                      'booked_at' => '2026-12-02T12:00:00.5+01:00', 'key' => 'phone-key-1')
      expect(mirror_log.string).to include("WMS mirror: GET #{path} from bns-wms-app (booked at ")
      expect(started).to be_empty
    end
  end

  describe '.run_worker' do
    let(:signals) { WmsClient::Mirror::SHUTDOWN_SIGNALS.to_h { |signal| [signal, Signal.trap(signal, 'DEFAULT')] } }

    # The handlers RSpec had, back after Temporal's worker took them.
    before { signals }
    after { signals.each { |signal, handler| Signal.trap(signal, handler) } }

    def run_worker
      thread = Thread.new { described_class.run_worker }
      thread.report_on_exception = false
      thread
    end

    def stop(thread)
      Process.kill('TERM', Process.pid)
      expect(thread.join(10)).to be(thread)
      thread.value
    end

    it 'waits for SIGTERM while disabled, waking up now and then' do
      stub_const('WmsClient::Mirror::IDLE_WAKE_UP', 0.01)
      configure(enabled: false)
      thread = run_worker
      wait_for { mirror_log.string.include?('WMS mirror disabled') }
      sleep 0.05
      expect(stop(thread)).to be_nil
      expect(Temporalio::Client).not_to have_received(:connect)
    end

    # In a process of its own, where its thread is the only one: a wait for good would be a deadlock to Ruby, which
    # aborts the process (the deployment would crash-loop where Temporal doesn't exist yet).
    it 'idles as the only thread of its process while disabled, and exits cleanly on SIGTERM' do
      script = <<~RUBY
        require 'wms_client'
        WmsClient::Mirror.configure(enabled: false, address: 'temporal.test:7233', namespace: 'wms', source: 'wms')
        WmsClient::Mirror.run_worker
      RUBY
      Open3.popen2e(RbConfig.ruby, '-I', lib, '-e', script) do |_, output, status|
        expect(output.gets).to include('WMS mirror disabled')
        sleep 0.5
        expect(status).to be_alive
        Process.kill('TERM', status.pid)
        expect(status.value).to be_success, output.read
      end
    end

    it 'keeps trying to reach Temporal until a shutdown signal' do
      configure
      allow(Temporalio::Client).to receive(:connect).and_raise(RuntimeError, 'connection refused')
      thread = run_worker
      wait_for { mirror_log.string.include?('next try in 1 s') }
      expect(stop(thread)).to be_nil
      expect(mirror_log.string).to include("WMS mirror: Temporal at temporal.test:7233 can't be reached " \
                                           '(connection refused), next try in 1 s')
    end
  end
end
