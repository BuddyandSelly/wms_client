require 'temporalio/workflow'

module WmsClient
  module Mirror
    # The calls of one variation (or of the "misc" sequence), strictly one after another, in the order `start` sent
    # them. A call that fails for good (Rejected, or Expired after three days) goes to on_error and failed_calls,
    # and the next one runs. Completes when no call came for IDLE, and continues as new after CALLS_PER_RUN.
    class SequenceWorkflow < Temporalio::Workflow::Definition
      workflow_name 'WmsMirrorSequence'

      # state: what the previous run handed on (continue as new): the calls still queued and the failed ones.
      workflow_init
      def initialize(state = nil)
        super()
        state ||= {}
        @queue = Array(state['queue'])
        @failed_calls = Array(state['failed_calls'])
        @calls = 0
      end

      def execute(_state = nil)
        loop do
          return @failed_calls unless next_call?

          run(@queue.shift)
          @calls += 1
          next unless @calls >= CALLS_PER_RUN || Temporalio::Workflow.continue_as_new_suggested

          raise Temporalio::Workflow::ContinueAsNewError.new({ 'queue' => @queue, 'failed_calls' => @failed_calls })
        end
      end

      # The calls that failed for good, with their error and when.
      workflow_query_attr_reader :failed_calls

      workflow_signal
      def enqueue(call)
        @queue << call
      end

      private

      # Whether a call is queued, after waiting up to IDLE for one.
      def next_call?
        Temporalio::Workflow.timeout(IDLE) { Temporalio::Workflow.wait_condition { !@queue.empty? } }
        true
      rescue Timeout::Error
        # A call may have come with the timer.
        !@queue.empty?
      end

      def run(call)
        Temporalio::Workflow.upsert_memo(Mirror.summary(call))
        Temporalio::Workflow.execute_activity(CallActivity, call, summary: Mirror.describe(call), **CALL_OPTIONS)
      rescue Temporalio::Error::ActivityError => e
        # A canceled sequence stops.
        raise if Temporalio::Error.canceled?(e)

        failure = Mirror.failure(call, e, Temporalio::Workflow.now.utc.iso8601(3))
        @failed_calls << failure
        report(failure)
      end

      def report(failure)
        Temporalio::Workflow.execute_activity(ReportActivity, failure, **REPORT_OPTIONS)
      rescue Temporalio::Error::ActivityError => e
        # The failure stays in failed_calls.
        Temporalio::Workflow.logger.warn("WMS mirror: reporting a failed call failed: #{e.message}")
      end
    end
  end
end
