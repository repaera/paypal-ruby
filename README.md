# PayPal Invoice Ruby Gem

A secure PayPal invoice integration for Ruby applications using hosted invoice pages without mandatory JavaScript requirements. This gem provides a Ruby interface to PayPal's Invoice API v2(per Aug 9, 2025) with built-in webhook support for Rack-based applications.

## Features

- **Secure Invoice Management**: Create, send, cancel, and manage PayPal invoices
- **Hosted Payment Pages**: Use PayPal's secure hosted invoice pages (no JavaScript required)
- **Webhook Integration**: Built-in Rack middleware for handling PayPal webhook events
- **OAuth 2.0 Authentication**: Secure client credentials flow with automatic token refresh
- **Comprehensive Error Handling**: Detailed error classes with response information
- **Test-Friendly**: Extensive test coverage with WebMock integration

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'paypal', github: 'repaera/paypal-ruby'
```

And then execute:

```bash
bundle install
```

## Configuration

Configure the gem with your PayPal API credentials:

```ruby
Paypal.configure do |config|
  config.client_id = 'your_paypal_client_id'
  config.client_secret = 'your_paypal_client_secret'
  config.webhook_id = 'your_webhook_id'
  config.sandbox = true # Set to false for production
end
```

## Usage

### Creating and Sending Invoices

```ruby
# Create a new invoice
invoice = Paypal::Invoice.create({
  detail: {
    currency_code: "USD",
    invoice_number: "INV-001",
    reference: "Order #12345",
    invoice_date: "2023-12-01",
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
      name: "Website Development",
      description: "Custom website development services",
      quantity: "1",
      unit_amount: { currency_code: "USD", value: "1500.00" }
    }
  ],
  amount: {
    breakdown: {
      item_total: { currency_code: "USD", value: "1500.00" }
    }
  }
})

# Send the invoice to the customer
invoice.send_invoice(
  subject: "Invoice for Website Development",
  message: "Please review and pay this invoice at your convenience."
)

# Get the hosted payment URL
payment_url = invoice.payment_url
puts "Customer can pay at: #{payment_url}"
```

### Managing Invoices

```ruby
# Find an existing invoice
invoice = Paypal::Invoice.find("INV2-XXXX-XXXX-XXXX-XXXX")

# List all invoices
invoices = Paypal::Invoice.list(page_size: 20, page: 1)

# Cancel an invoice
invoice.cancel(
  subject: "Invoice Cancelled",
  message: "This invoice has been cancelled."
)

# Send a reminder
invoice.remind(
  subject: "Payment Reminder",
  message: "This is a friendly reminder about your pending invoice."
)

# Delete an invoice
invoice.delete
```

### Webhook Integration

Handle PayPal webhook events automatically using the built-in Rack middleware:

#### Basic Webhook Setup

```ruby
# config/application.rb or middleware setup
require 'paypal'

use Paypal::WebhookMiddleware, {
  path: '/paypal/webhooks',
  webhook_id: 'your_webhook_id',
  handler: lambda do |event|
    case event[:event_type]
    when 'INVOICING.INVOICE.PAID'
      puts "Invoice #{event[:resource][:id]} was paid!"
      # Handle paid invoice
    when 'INVOICING.INVOICE.CANCELLED'
      puts "Invoice #{event[:resource][:id]} was cancelled"
      # Handle cancelled invoice
    end
  end
}
```

#### Rails Integration

Create a webhook controller:

```ruby
# app/controllers/paypal_webhooks_controller.rb
class PaypalWebhooksController < ApplicationController
  skip_before_action :verify_authenticity_token

  def create
    event = Paypal::Webhook.verify_and_process(
      request.body.read,
      request.headers.env.select { |k, _| k.start_with?('HTTP_PAYPAL') }
    ) do |webhook_event|
      handle_paypal_event(webhook_event)
    end

    render json: { status: 'success' }
  rescue Paypal::WebhookError => e
    render json: { error: e.message }, status: :bad_request
  end

  private

  def handle_paypal_event(event)
    case event[:event_type]
    when 'INVOICING.INVOICE.PAID'
      handle_invoice_paid(event)
    when 'INVOICING.INVOICE.CANCELLED'
      handle_invoice_cancelled(event)
    when 'INVOICING.INVOICE.REFUNDED'
      handle_invoice_refunded(event)
    end
  end

  def handle_invoice_paid(event)
    invoice_id = event[:resource][:id]
    # Update your database, send notifications, etc.
    Rails.logger.info "PayPal invoice #{invoice_id} was paid"
  end

  def handle_invoice_cancelled(event)
    invoice_id = event[:resource][:id]
    Rails.logger.info "PayPal invoice #{invoice_id} was cancelled"
  end

  def handle_invoice_refunded(event)
    invoice_id = event[:resource][:id]
    Rails.logger.info "PayPal invoice #{invoice_id} was refunded"
  end
end
```

Add the route:

```ruby
# config/routes.rb
Rails.application.routes.draw do
  post '/paypal/webhooks', to: 'paypal_webhooks#create'
end
```

#### Sinatra Integration

```ruby
require 'sinatra'
require 'paypal'

# Configure PayPal
Paypal.configure do |config|
  config.client_id = ENV['PAYPAL_CLIENT_ID']
  config.client_secret = ENV['PAYPAL_CLIENT_SECRET']
  config.sandbox = ENV['PAYPAL_SANDBOX'] == 'true'
  config.webhook_id = ENV['PAYPAL_WEBHOOK_ID']
end

# Use the webhook middleware
use Paypal::WebhookMiddleware, {
  path: '/paypal/webhooks',
  handler: lambda do |event|
    puts "Received PayPal webhook: #{event[:event_type]}"
    # Handle the event
  end
}

get '/create_invoice' do
  invoice = Paypal::Invoice.create({
    detail: {
      currency_code: "USD",
      invoice_number: "SINATRA-#{Time.now.to_i}"
    },
    # ... other invoice details
  })
  
  redirect invoice.payment_url
end
```

### Error Handling

The gem provides specific error classes for different scenarios:

```ruby
begin
  invoice = Paypal::Invoice.create(invalid_data)
rescue Paypal::ValidationError => e
  puts "Invalid invoice data: #{e.message}"
rescue Paypal::APIError => e
  puts "PayPal API error: #{e.message}"
  puts "Response code: #{e.response.code}" if e.response
rescue Paypal::ConfigurationError => e
  puts "Configuration error: #{e.message}"
end
```

### Environment Variables

For security, it's recommended to use environment variables for configuration:

```ruby
Paypal.configure do |config|
  config.client_id = ENV['PAYPAL_CLIENT_ID']
  config.client_secret = ENV['PAYPAL_CLIENT_SECRET']
  config.webhook_id = ENV['PAYPAL_WEBHOOK_ID']
  config.sandbox = ENV['PAYPAL_ENVIRONMENT'] == 'sandbox'
end
```

## Testing

The gem includes comprehensive test coverage and WebMock integration. To run tests:

```bash
bundle exec rake test
```

For testing in your application, you can stub PayPal API calls:

```ruby
# In your test helper
require 'webmock'
require 'paypal'

# Stub PayPal authentication
stub_request(:post, "https://api.sandbox.paypal.com/v1/oauth2/token")
  .to_return(
    status: 200,
    body: { access_token: "test_token", expires_in: 32400 }.to_json
  )

# Stub invoice creation
stub_request(:post, "https://api.sandbox.paypal.com/v2/invoicing/invoices")
  .to_return(
    status: 201,
    body: { id: "INV-123", status: "DRAFT" }.to_json
  )
```

## Development

After checking out the repo, run `bin/setup` to install dependencies. Then, run `rake test` to run the tests. You can also run `bin/console` for an interactive prompt that will allow you to experiment.

To install this gem onto your local machine, run `bundle exec rake install`. To release a new version, update the version number in `version.rb`, and then run `bundle exec rake release`, which will create a git tag for the version, push git commits and the created tag, and push the `.gem` file to [rubygems.org](https://rubygems.org).

## Security Considerations

- Always use HTTPS endpoints in production
- Keep your PayPal client credentials secure
- Validate webhook signatures (automatically handled by the gem)
- Use environment variables for sensitive configuration
- Regularly rotate your PayPal API credentials

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/repaera/paypal-ruby. This project is intended to be a safe, welcoming space for collaboration, and contributors are expected to adhere to the [code of conduct](https://github.com/repaera/paypal-ruby/blob/main/CODE_OF_CONDUCT.md).

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).

## Code of Conduct

Everyone interacting in the PayPal Ruby project's codebases, issue trackers, chat rooms and mailing lists is expected to follow the [code of conduct](https://github.com/repaera/paypal-ruby/blob/main/CODE_OF_CONDUCT.md).
