# frozen_string_literal: true

module Paypal
  class Invoice
    attr_reader :client, :id, :attributes

    def initialize(attributes = {})
      @client = Paypal.client
      @attributes = attributes.with_indifferent_access
      @id = @attributes[:id] || @attributes["id"]
    end

    class << self
      def create(attributes = {})
        invoice = new(attributes)
        invoice.save
      end

      def find(invoice_id)
        response = Paypal.client.get("/v2/invoicing/invoices/#{invoice_id}")
        new(response.parsed_response)
      end

      def list(page_size: 20, page: 1, total_required: false)
        query_params = {
          page_size: page_size,
          page: page,
          total_required: total_required
        }

        response = Paypal.client.get("/v2/invoicing/invoices", query_params)
        response.parsed_response
      end
    end

    def save
      if persisted?
        update
      else
        create
      end
    end

    def create
      validate_required_fields!

      response = client.post("/v2/invoicing/invoices", invoice_payload)
      @attributes = response.parsed_response.with_indifferent_access
      @id = @attributes[:id]
      self
    end

    def update
      validate_id!

      response = client.put("/v2/invoicing/invoices/#{id}", invoice_payload)
      @attributes = response.parsed_response.with_indifferent_access
      self
    end

    def send_invoice(subject: nil, message: nil, send_to_recipient: true, send_to_invoicer: false)
      validate_id!

      payload = {
        send_to_recipient: send_to_recipient,
        send_to_invoicer: send_to_invoicer
      }

      payload[:subject] = subject if subject
      payload[:note] = message if message

      client.post("/v2/invoicing/invoices/#{id}/send", payload)
      true
    end

    def cancel(subject: nil, message: nil, send_to_recipient: true, send_to_invoicer: false)
      validate_id!

      payload = {
        send_to_recipient: send_to_recipient,
        send_to_invoicer: send_to_invoicer
      }

      payload[:subject] = subject if subject
      payload[:note] = message if message

      client.post("/v2/invoicing/invoices/#{id}/cancel", payload)
      true
    end

    def remind(subject: nil, message: nil, send_to_recipient: true)
      validate_id!

      payload = {
        send_to_recipient: send_to_recipient
      }

      payload[:subject] = subject if subject
      payload[:note] = message if message

      client.post("/v2/invoicing/invoices/#{id}/remind", payload)
      true
    end

    def delete
      validate_id!
      client.delete("/v2/invoicing/invoices/#{id}")
      true
    end

    def persisted?
      id.present?
    end

    def status
      @attributes[:status]
    end

    def href
      @attributes[:links]&.find { |link| link[:rel] == "self" }&.dig(:href)
    end

    def payment_url
      @attributes[:links]&.find { |link| link[:rel] == "payer-view" }&.dig(:href)
    end

    private

    def validate_id!
      raise ValidationError, "Invoice ID is required" unless id.present?
    end

    def validate_required_fields!
      required_fields = %w[detail]
      required_fields.each do |field|
        raise ValidationError, "#{field.capitalize} is required" unless @attributes[field].present?
      end

      validate_detail_fields!
    end

    def validate_detail_fields!
      detail = @attributes[:detail]
      raise ValidationError, "Invoice detail is required" unless detail.is_a?(Hash)

      required_detail_fields = %w[currency_code]
      required_detail_fields.each do |field|
        raise ValidationError, "Invoice detail #{field.gsub("_", " ")} is required" unless detail[field].present?
      end
    end

    def invoice_payload
      payload = @attributes.except(:id, :status, :href, :links).deep_stringify_keys

      # Ensure we have primary_recipients
      if payload["primary_recipients"].blank?
        payload["primary_recipients"] = [{ "billing_info" => { "email_address" => "" } }]
      end

      payload
    end
  end
end
