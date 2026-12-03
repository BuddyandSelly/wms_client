require 'temporalio/activity'

module WmsClient
  module Mirror
    # Hands a call that failed for good to on_error, in the worker's process (a workflow can't call out).
    class ReportActivity < Temporalio::Activity::Definition
      activity_name 'WmsMirrorReport'

      def execute(failure)
        type, message = failure['error'].values_at('type', 'message')
        error = type == Rejected.name ? Rejected.new(message) : Expired.new(message)
        Mirror.failed(error, failure['call'])
        nil
      end
    end
  end
end
