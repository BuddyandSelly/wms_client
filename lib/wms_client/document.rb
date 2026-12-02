# frozen_string_literal: true

module WmsClient
  module Document
    include WmsClient::Endpoint
    include WmsClient::Request

    DOWNLOAD_DOCUMENT = '/documents/{documentId}'

    class << self
      def download(document_id, headers = {}, &block)
        get(build_endpoint(DOWNLOAD_DOCUMENT, document: document_id), headers, &block)
      end
    end
  end
end
