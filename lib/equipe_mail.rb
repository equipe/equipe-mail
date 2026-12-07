require 'active_support'
require 'active_support/core_ext'
require 'resend'
require 'resend/mailer'
require 'equipe_mail/version'

module EquipeMail
  # Resend answered that it cannot take the mail right now: worth another try later.
  class Unavailable < Resend::Error; end

  autoload :Addresses, 'equipe_mail/addresses'
  autoload :Delivery, 'equipe_mail/delivery'
  autoload :DeliveryJob, 'equipe_mail/delivery_job'
  autoload :DeliveryStatus, 'equipe_mail/delivery_status'
  autoload :Mailer, 'equipe_mail/mailer'
  autoload :Webhook, 'equipe_mail/webhook'
  autoload :WebhooksController, 'equipe_mail/webhooks_controller'

  mattr_writer :api_key, :webhook_secret

  def self.api_key
    @@api_key || credential(:api_key)
  end

  def self.webhook_secret
    @@webhook_secret || credential(:webhook_secret)
  end

  def self.credential(name)
    Rails.application.credentials.dig(:resend, name) if defined?(Rails.application) && Rails.application
  end
end

require 'equipe_mail/railtie' if defined?(Rails::Railtie)
