# frozen_string_literal: true

require 'logger'
require 'stringio'
require 'temporalio/testing'
require 'temporalio/worker'
require 'timeout'

# WmsClient::Mirror keeps its settings and its Temporal client on the module. An example that needs Temporal gets a
# time-skipping test server of its own (the SDK downloads it on first use), so the time one skips doesn't reach the
# next.
module TemporalHelpers
  def temporal_env
    @temporal_env ||= Temporalio::Testing::WorkflowEnvironment.start_time_skipping(logger: Logger.new(nil))
  end

  def stop_temporal_env
    @temporal_env&.shutdown
  end

  # The mirror's log, to read in the examples.
  def mirror_log
    @mirror_log ||= StringIO.new
  end

  # Mirror settings with which start reaches the example's test server.
  def configure_mirror(task_queue: WmsClient::Mirror::TASK_QUEUE, source: 'buddy', **settings)
    WmsClient::Mirror.configure(enabled: true, address: 'temporal.test:7233', namespace: temporal_env.client.namespace,
                                source:, task_queue:, logger: Logger.new(mirror_log), **settings)
    allow(Temporalio::Runtime).to receive(:new).and_return(Temporalio::Runtime.default)
    allow(Temporalio::Client).to receive(:connect).and_return(temporal_env.client)
    task_queue
  end

  def reset_mirror!
    WmsClient::Mirror.configure(enabled: false, address: nil, namespace: nil, source: nil)
    WmsClient::Mirror.logger = nil
    # The runtime lasts as long as the process otherwise.
    WmsClient::Mirror.instance_variable_set(:@runtime, nil)
    WmsClient::Mirror::INHERITED.clear
  end

  # Runs the mirror's worker on the task queue while the block runs.
  def with_mirror_worker(task_queue, &)
    Temporalio::Worker.new(
      client: temporal_env.client, task_queue:, logger: Logger.new(nil),
      workflows: [WmsClient::Mirror::SequenceWorkflow],
      activities: [WmsClient::Mirror::CallActivity, WmsClient::Mirror::ReportActivity]
    ).run(&)
  end

  # Lets the test server skip time while the block waits, as it does for the result of a workflow the client started
  # itself (a signal-with-start gets no such handle).
  def skipping_time(&)
    temporal_env.time_skipping_unlocked(&)
  end

  # Waits for a condition another thread makes true.
  def wait_for(seconds = 10)
    deadline = Time.now + seconds
    sleep 0.05 until yield || Time.now > deadline
    expect(yield).to be_truthy
  end
end
