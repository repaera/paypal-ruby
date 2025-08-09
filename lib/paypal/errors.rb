# frozen_string_literal: true

module Paypal
  class Error < StandardError; end

  class ConfigurationError < Error; end
  class AuthenticationError < Error; end

  class APIError < Error
    attr_reader :response, :error_code, :error_details

    def initialize(message, response = nil)
      super(message)
      @response = response

      return unless response&.parsed_response.is_a?(Hash)

      @error_code = response.parsed_response["name"]
      @error_details = response.parsed_response["details"]
    end
  end

  class ValidationError < Error; end
  class WebhookError < Error; end
end
