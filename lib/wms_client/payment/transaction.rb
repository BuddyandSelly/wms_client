# frozen_string_literal: true

module WmsClient
  module Payment
    class Transaction
      include WmsClient::Endpoint
      include WmsClient::Request

      FIND_PAYMENT_TRANSACTIONS = '/payments/transactions/{transactionTypeId}'

      class << self
        def find(transaction_type_id, headers = {}, &block)
          get(build_endpoint(FIND_PAYMENT_TRANSACTIONS, transaction_type: transaction_type_id), headers, &block)
        end
      end
    end
  end
end
