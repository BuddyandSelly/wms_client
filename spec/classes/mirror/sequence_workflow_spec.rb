# frozen_string_literal: true

require 'spec_helper'

# Against Temporal's time-skipping test server, with the WMS stubbed: what reaches the WMS, in which order, and what
# becomes of the calls that fail.
RSpec.describe WmsClient::Mirror::SequenceWorkflow, :temporal do
  let(:errors) { Queue.new }
  let(:task_queue) { configure_mirror(on_error: ->(error, call) { errors << [error, call] }) }
  let(:url) { %r{\Ahttps://www\.example\.com/rest/items/1/variations/5/stock/correction\z} }
  # What reached the WMS, in order: the body's quantity and the headers of each request.
  let(:requests) { [] }
  let(:time) { /\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z\z/ }

  before do
    configure_client(attempt_count: 0)
    task_queue
  end

  def ok
    { status: 200, body: '[]', headers: { 'Content-Type' => 'application/json' } }
  end

  def refusal(status, message)
    { status:, body: { 'error' => { 'code' => status, 'message' => message } }.to_json,
      headers: { 'Content-Type' => 'application/json' } }
  end

  def shortage
    refusal(500, 'Quantity too small on warehouse location.')
  end

  # The WMS answers each correction with the block's answer for its quantity and attempt.
  def wms
    attempts = Hash.new(0)
    stub_request(:put, url).to_return do |request|
      quantity = JSON.parse(request.body)['quantity']
      requests << { quantity:, key: request.headers['Idempotency-Key'], request_id: request.headers['X-Request-Id'],
                    booked_at: request.headers['X-Booked-At'], source: request.headers['X-Mirror-Source'] }
      yield quantity, attempts[quantity] += 1
    end
  end

  # Corrections of variation 5, as the app mirrors them; the id of their one sequence.
  def correct(*quantities)
    ids = quantities.map do |quantity|
      WmsClient::Mirror.start(PlentyClient::Item::Variation::Stock, :update_corrections, 1, 5,
                              { 'quantity' => quantity })
    end
    expect(ids.uniq).to eq(['wms-mirror-variation-5'])
    ids.first
  end

  # A correction of variation 5 as the phone app made it, through buddy-wms's intake.
  def correct_from_the_phone(quantity, booked_at:)
    WmsClient::Mirror.start_http('PUT', '/rest/items/1/variations/5/stock/correction', { 'quantity' => quantity },
                                 source: 'bns-wms-app', booked_at:, key: "phone-#{quantity}")
  end

  def handle(id)
    temporal_env.client.workflow_handle(id)
  end

  before { stub_const('PlentyClient::Item::Variation::Stock', Module.new) }

  it "runs a variation's calls one after another, and tries a shortage again with the same headers" do
    wms { |quantity, attempt| quantity == 7 && attempt == 1 ? shortage : ok }
    with_mirror_worker(task_queue) do
      id = correct(7, 0, 1)
      expect(skipping_time { handle(id).result }).to eq([])
    end

    expect(requests.map { |request| request[:quantity] }).to eq([7, 7, 0, 1])
    first, again, *others = requests
    expect(again).to eq(first)
    expect(first).to include(key: first[:request_id], booked_at: time, source: 'buddy')
    expect(others.map { |request| request[:key] }.uniq.size).to eq(2)
    expect(others.map { |request| request[:key] }).not_to include(first[:key])
  end

  it "keeps one order per variation across the apps' calls and the phone's raw ones" do
    wms { |quantity, attempt| quantity == 2 && attempt == 1 ? shortage : ok }
    with_mirror_worker(task_queue) do
      ids = [correct_from_the_phone(2, booked_at: '2026-12-02T11:00:00Z'), correct(0),
             correct_from_the_phone(1, booked_at: Time.utc(2026, 12, 2, 11, 1))]
      expect(ids.uniq).to eq(['wms-mirror-variation-5'])
      expect(skipping_time { handle(ids.first).result }).to eq([])
    end

    expect(requests.map { |request| request.values_at(:quantity, :source) })
      .to eq([[2, 'bns-wms-app'], [2, 'bns-wms-app'], [0, 'buddy'], [1, 'bns-wms-app']])
    expect(requests.values_at(0, 1, 3).map { |request| request.values_at(:key, :booked_at) })
      .to eq([%w[phone-2 2026-12-02T11:00:00.000Z], %w[phone-2 2026-12-02T11:00:00.000Z],
              %w[phone-1 2026-12-02T11:01:00.000Z]])
  end

  it 'shows the call it is on in its memo' do
    wms { ok }
    with_mirror_worker(task_queue) do
      id = correct(1)
      skipping_time { handle(id).result }
      expect(handle(id).describe.memo).to eq('endpoint' => 'Item::Variation::Stock', 'method' => 'update_corrections',
                                             'source' => 'buddy', 'booked_at' => requests.first[:booked_at])
      correct_from_the_phone(2, booked_at: '2026-12-02T11:00:00Z')
      skipping_time { handle(id).result }
      expect(handle(id).describe.memo).to eq('verb' => 'put', 'path' => '/items/1/variations/5/stock/correction',
                                             'source' => 'bns-wms-app', 'booked_at' => '2026-12-02T11:00:00.000Z')
    end
  end

  it 'hands a call the WMS refuses to on_error and failed_calls, and runs the next one' do
    wms { |quantity| quantity == 9 ? refusal(422, 'validation error found') : ok }
    failed = nil
    with_mirror_worker(task_queue) do
      id = correct(9, 1)
      wait_for { requests.size == 2 }
      failed = handle(id).query('failed_calls')
      expect(skipping_time { handle(id).result }).to eq(failed)
    end

    expect(failed).to match(
      [{ 'call' => hash_including('args' => [1, 5, { 'quantity' => 9 }], 'key' => requests.first[:key]),
         'error' => { 'type' => 'WmsClient::Mirror::Rejected',
                      'message' => a_string_including('HTTP status: 422', 'validation error found') },
         'failed_at' => time }]
    )
    error, call = errors.pop(timeout: 5)
    expect(error).to be_a(WmsClient::Mirror::Rejected)
    expect(error.message).to eq(failed.first['error']['message'])
    expect(call).to eq(failed.first['call'])
    expect(requests.map { |request| request[:quantity] }).to eq([9, 1])
  end

  it 'gives up on a call still failing after three days, and runs the next one' do
    wms { |quantity| quantity == 7 ? shortage : ok }
    failed = nil
    with_mirror_worker(task_queue) do
      id = correct(7, 1)
      failed = skipping_time { handle(id).result }
    end

    expect(failed).to match(
      [{ 'call' => hash_including('args' => [1, 5, { 'quantity' => 7 }]),
         'error' => { 'type' => 'WmsClient::Mirror::Expired',
                      'message' => a_string_starting_with('Still failing after 3 days: Invalid response: ' \
                                                          'HTTP status: 500').and(including('Quantity too small')) },
         'failed_at' => time }]
    )
    expect(Time.iso8601(failed.first['failed_at']) - Time.iso8601(failed.first['call']['booked_at']))
      .to be_within(3600).of(3 * 86_400)
    expect(requests.count { |request| request[:quantity] == 7 }).to be > 100
    expect(requests.last[:quantity]).to eq(1)
    error, call = errors.pop(timeout: 5)
    expect(error).to be_a(WmsClient::Mirror::Expired)
    expect(call['args']).to eq([1, 5, { 'quantity' => 7 }])
  end

  it 'keeps a failed call it cannot report in failed_calls, and goes on' do
    stub_const('WmsClient::Mirror::REPORT_OPTIONS',
               { start_to_close_timeout: 10, retry_policy: Temporalio::RetryPolicy.new(max_attempts: 1) })
    allow(WmsClient::Mirror).to receive(:failed).and_raise('reporting is down')
    wms { |quantity| quantity == 9 ? refusal(422, 'validation error found') : ok }
    with_mirror_worker(task_queue) do
      id = correct(9, 1)
      expect(skipping_time { handle(id).result })
        .to match([hash_including('error' => hash_including('type' => 'WmsClient::Mirror::Rejected'))])
    end
    expect(requests.map { |request| request[:quantity] }).to eq([9, 1])
  end

  it 'continues as new after CALLS_PER_RUN calls, with the calls still queued and the failed ones' do
    stub_const('WmsClient::Mirror::CALLS_PER_RUN', 2)
    queued = Queue.new
    wms do |quantity|
      queued.pop if quantity == 1
      quantity == 2 ? refusal(422, 'validation error found') : ok
    end
    with_mirror_worker(task_queue) do
      id = correct(1, 2, 3)
      first_run = handle(id).describe.run_id
      queued << :all
      expect(skipping_time { handle(id).result })
        .to match([hash_including('call' => hash_including('args' => [1, 5, { 'quantity' => 2 }]))])
      expect(handle(id).describe.run_id).not_to eq(first_run)
    end
    expect(requests.map { |request| request[:quantity] }).to eq([1, 2, 3])
  end

  it 'stops when someone cancels it' do
    wms { shortage }
    with_mirror_worker(task_queue) do
      id = correct(7)
      wait_for { requests.any? }
      handle(id).cancel
      expect { skipping_time { handle(id).result } }.to raise_error(Temporalio::Error::WorkflowFailedError) do |error|
        expect(error.cause).to be_a(Temporalio::Error::CanceledError)
      end
    end
    expect(errors).to be_empty
  end

  describe 'WmsClient::Mirror.run_worker' do
    let(:signals) { WmsClient::Mirror::SHUTDOWN_SIGNALS.to_h { |signal| [signal, Signal.trap(signal, 'DEFAULT')] } }

    # The handlers RSpec had, back after Temporal's worker took them.
    before { signals }
    after { signals.each { |signal, handler| Signal.trap(signal, handler) } }

    it 'runs the worker once Temporal answers, until SIGTERM' do
      tries = 0
      allow(Temporalio::Client).to receive(:connect) do |*, lazy_connect: false, **|
        tries += 1 unless lazy_connect
        raise 'connection refused' if tries == 1

        temporal_env.client
      end
      wms { ok }
      correct(1)
      worker = Thread.new { WmsClient::Mirror.run_worker }
      wait_for(15) { requests.any? }
      Process.kill('TERM', Process.pid)
      expect(worker.join(15)).to be(worker)
      expect(mirror_log.string).to include("can't be reached (connection refused), next try in 1 s")
      expect(tries).to eq(2)
    end
  end
end
