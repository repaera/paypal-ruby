# frozen_string_literal: true

module Paypal
  class Configuration
    SANDBOX_BASE_URL = "https://api.sandbox.paypal.com"
    LIVE_BASE_URL = "https://api.paypal.com"

    attr_accessor :client_id, :client_secret, :sandbox, :webhook_id

    def initialize
      @sandbox = true
      @webhook_id = nil
    end

    def base_url
      sandbox ? SANDBOX_BASE_URL : LIVE_BASE_URL
    end

    def valid?
      client_id.present? && client_secret.present?
    end

    def environment
      sandbox ? :sandbox : :live
    end
  end
end
