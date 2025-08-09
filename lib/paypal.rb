# frozen_string_literal: true

require "httparty"
require "active_support/core_ext/hash/indifferent_access"
require "active_support/core_ext/hash/keys"
require "active_support/core_ext/object/blank"
require "rack"

require_relative "paypal/version"
require_relative "paypal/configuration"
require_relative "paypal/client"
require_relative "paypal/invoice"
require_relative "paypal/webhook"
require_relative "paypal/errors"

module Paypal
  class << self
    attr_writer :configuration

    def configuration
      @configuration ||= Configuration.new
    end

    def configure
      yield(configuration)
    end

    def client
      @client ||= Client.new(configuration)
    end

    def reset!
      @configuration = nil
      @client = nil
    end
  end
end
