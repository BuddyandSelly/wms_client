# frozen_string_literal: true

module WmsClient
  module Warehouse
    include WmsClient::Request
    extend WmsClient::Concerns::RestRoutes

    skip_rest_routes :update, :destroy

    private_class_method def self.base_path
      '/stockmanagement/warehouses'
    end
  end
end
