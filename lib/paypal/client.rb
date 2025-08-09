# frozen_string_literal: true

require "base64"
require "securerandom"

module Paypal
  class Client
    include HTTParty

    attr_reader :configuration

    def initialize(configuration)
      @configuration = configuration
      validate_configuration!
      self.class.base_uri configuration.base_url
    end

    def get_access_token
      return @access_token if @access_token && !token_expired?

      response = self.class.post("/v1/oauth2/token", {
                                   headers: {
                                     "Accept" => "application/json",
                                     "Accept-Language" => "en_US",
                                     "Authorization" => basic_auth_header
                                   },
                                   body: "grant_type=client_credentials"
                                 })

      handle_response(response)

      token_data = response.parsed_response
      @access_token = token_data["access_token"]
      @token_expires_at = Time.now + token_data["expires_in"].to_i

      @access_token
    end

    def post(endpoint, body = {}, headers = {})
      make_request(:post, endpoint, body, headers)
    end

    def get(endpoint, query = {}, headers = {})
      make_request(:get, endpoint, nil, headers.merge(query: query))
    end

    def put(endpoint, body = {}, headers = {})
      make_request(:put, endpoint, body, headers)
    end

    def delete(endpoint, headers = {})
      make_request(:delete, endpoint, nil, headers)
    end

    private

    def make_request(method, endpoint, body = nil, headers = {})
      headers = headers.dup
      query_params = headers.delete(:query)

      options = {
        headers: default_headers.merge(headers)
      }

      options[:body] = body.to_json if body && method != :get
      options[:query] = query_params if query_params

      response = self.class.send(method, endpoint, options)
      handle_response(response)
      response
    end

    def default_headers
      {
        "Content-Type" => "application/json",
        "Accept" => "application/json",
        "Authorization" => "Bearer #{get_access_token}",
        "PayPal-Request-Id" => SecureRandom.uuid
      }
    end

    def basic_auth_header
      credentials = Base64.strict_encode64("#{configuration.client_id}:#{configuration.client_secret}")
      "Basic #{credentials}"
    end

    def token_expired?
      return true unless @token_expires_at

      @token_expires_at <= Time.now + 60
    end

    def validate_configuration!
      raise ConfigurationError, "PayPal client_id is required" unless configuration.client_id.present?
      raise ConfigurationError, "PayPal client_secret is required" unless configuration.client_secret.present?
    end

    def handle_response(response)
      case response.code
      when 200..299
        # Success - do nothing
      when 400..499
        error_message = parse_error_message(response)
        raise APIError.new("Client error: #{error_message}", response)
      when 500..599
        error_message = parse_error_message(response)
        raise APIError.new("Server error: #{error_message}", response)
      else
        raise APIError.new("Unexpected response code: #{response.code}", response)
      end
    end

    def parse_error_message(response)
      if response.parsed_response.is_a?(Hash)
        response.parsed_response["message"] ||
          response.parsed_response["error_description"] ||
          "HTTP #{response.code}"
      else
        "HTTP #{response.code}"
      end
    end
  end
end
