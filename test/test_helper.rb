# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "paypal"

require "test-unit"
require "mocha/test_unit"
require "webmock/test_unit"
require "rack/test"

WebMock.disable_net_connect!(allow_localhost: true)

module TestHelpers
  def setup_paypal_configuration
    Paypal.configure do |config|
      config.client_id = "test_client_id"
      config.client_secret = "test_client_secret"
      config.sandbox = true
      config.webhook_id = "test_webhook_id"
    end
  end

  def paypal_access_token_response
    {
      access_token: "test_access_token",
      token_type: "Bearer",
      expires_in: 32_400
    }
  end

  def stub_paypal_auth
    stub_request(:post, "https://api.sandbox.paypal.com/v1/oauth2/token")
      .to_return(
        status: 200,
        body: paypal_access_token_response.to_json,
        headers: { "Content-Type" => "application/json" }
      )
  end

  def sample_invoice_data
    {
      detail: {
        currency_code: "USD",
        invoice_number: "INV-001",
        reference: "Test invoice",
        invoice_date: "2023-01-15",
        note: "Thank you for your business"
      },
      invoicer: {
        name: { given_name: "John", surname: "Doe" },
        email_address: "merchant@example.com"
      },
      primary_recipients: [
        {
          billing_info: {
            name: { given_name: "Jane", surname: "Smith" },
            email_address: "customer@example.com"
          }
        }
      ],
      items: [
        {
          name: "Test Product",
          description: "A test product",
          quantity: "1",
          unit_amount: { currency_code: "USD", value: "100.00" }
        }
      ],
      amount: {
        breakdown: {
          item_total: { currency_code: "USD", value: "100.00" }
        }
      }
    }
  end
end
