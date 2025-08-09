# frozen_string_literal: true

require "test_helper"

class InvoiceTest < Test::Unit::TestCase
  include TestHelpers

  def setup
    Paypal.reset!
    setup_paypal_configuration
    stub_paypal_auth
  end

  def teardown
    WebMock.reset!
  end

  test "create invoice with valid data" do
    invoice_response = sample_invoice_data.merge(
      id: "INV2-XXXX-XXXX-XXXX-XXXX",
      status: "DRAFT",
      href: "https://api.sandbox.paypal.com/v2/invoicing/invoices/INV2-XXXX-XXXX-XXXX-XXXX"
    )

    stub_request(:post, "https://api.sandbox.paypal.com/v2/invoicing/invoices")
      .to_return(
        status: 201,
        body: invoice_response.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    invoice = Paypal::Invoice.create(sample_invoice_data)

    assert_equal "INV2-XXXX-XXXX-XXXX-XXXX", invoice.id
    assert_equal "DRAFT", invoice.status
    assert invoice.persisted?
  end

  test "create invoice validates required fields" do
    assert_raise(Paypal::ValidationError) do
      Paypal::Invoice.create({})
    end
  end

  test "create invoice validates detail fields" do
    assert_raise(Paypal::ValidationError) do
      Paypal::Invoice.create(detail: {})
    end
  end

  test "find invoice by id" do
    invoice_id = "INV2-XXXX-XXXX-XXXX-XXXX"
    invoice_data = sample_invoice_data.merge(
      id: invoice_id,
      status: "DRAFT"
    )

    stub_request(:get, "https://api.sandbox.paypal.com/v2/invoicing/invoices/#{invoice_id}")
      .to_return(
        status: 200,
        body: invoice_data.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    invoice = Paypal::Invoice.find(invoice_id)

    assert_equal invoice_id, invoice.id
    assert_equal "DRAFT", invoice.status
  end

  test "list invoices" do
    invoices_response = {
      invoices: [sample_invoice_data.merge(id: "INV-1"), sample_invoice_data.merge(id: "INV-2")],
      total_pages: 1,
      total_items: 2
    }

    stub_request(:get, "https://api.sandbox.paypal.com/v2/invoicing/invoices")
      .with(query: { "page_size" => 20, "page" => 1, "total_required" => false })
      .to_return(
        status: 200,
        body: invoices_response.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    result = Paypal::Invoice.list

    assert_equal 2, result["total_items"]
    assert_equal 2, result["invoices"].length
  end

  test "send invoice" do
    invoice = Paypal::Invoice.new(sample_invoice_data.merge(id: "INV-123"))

    stub_request(:post, "https://api.sandbox.paypal.com/v2/invoicing/invoices/INV-123/send")
      .with(body: hash_including({
                                   "send_to_recipient" => true,
                                   "send_to_invoicer" => false
                                 }))
      .to_return(status: 202)

    result = invoice.send_invoice

    assert result
  end

  test "send invoice requires id" do
    invoice = Paypal::Invoice.new(sample_invoice_data)

    assert_raise(Paypal::ValidationError) do
      invoice.send_invoice
    end
  end

  test "cancel invoice" do
    invoice = Paypal::Invoice.new(sample_invoice_data.merge(id: "INV-123"))

    stub_request(:post, "https://api.sandbox.paypal.com/v2/invoicing/invoices/INV-123/cancel")
      .to_return(status: 204)

    result = invoice.cancel(subject: "Invoice cancelled", message: "Order cancelled by customer")

    assert result
  end

  test "remind invoice" do
    invoice = Paypal::Invoice.new(sample_invoice_data.merge(id: "INV-123"))

    stub_request(:post, "https://api.sandbox.paypal.com/v2/invoicing/invoices/INV-123/remind")
      .to_return(status: 204)

    result = invoice.remind

    assert result
  end

  test "delete invoice" do
    invoice = Paypal::Invoice.new(sample_invoice_data.merge(id: "INV-123"))

    stub_request(:delete, "https://api.sandbox.paypal.com/v2/invoicing/invoices/INV-123")
      .to_return(status: 204)

    result = invoice.delete

    assert result
  end

  test "update existing invoice" do
    invoice = Paypal::Invoice.new(sample_invoice_data.merge(id: "INV-123"))
    updated_data = invoice.attributes.merge(detail: invoice.attributes[:detail].merge(note: "Updated note"))

    stub_request(:put, "https://api.sandbox.paypal.com/v2/invoicing/invoices/INV-123")
      .to_return(
        status: 200,
        body: updated_data.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    invoice.attributes[:detail][:note] = "Updated note"
    result = invoice.save

    assert_equal "Updated note", result.attributes.dig(:detail, :note)
  end

  test "payment_url returns correct URL from links" do
    invoice_data = sample_invoice_data.merge(
      id: "INV-123",
      links: [
        { rel: "self", href: "https://api.sandbox.paypal.com/v2/invoicing/invoices/INV-123" },
        { rel: "payer-view", href: "https://www.sandbox.paypal.com/invoice/p/#INV-123" }
      ]
    )

    invoice = Paypal::Invoice.new(invoice_data)

    assert_equal "https://www.sandbox.paypal.com/invoice/p/#INV-123", invoice.payment_url
  end
end
