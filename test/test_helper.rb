ENV['RAILS_ENV'] = 'test'
ENV['DATABASE_URL'] = 'sqlite3::memory:'

require 'rails'
require 'active_record/railtie'
require 'action_controller/railtie'
require 'action_mailer/railtie'
require 'active_job/railtie'
require 'equipe_mail'

class TestApp < Rails::Application
  config.root = File.expand_path('..', __dir__)
  config.eager_load = false
  config.secret_key_base = 'test'
  config.logger = Logger.new(nil)
  config.active_job.queue_adapter = :test
  config.action_mailer.delivery_method = :test
  config.hosts.clear
  config.action_dispatch.show_exceptions = :none
end

EquipeMail.api_key = 're_test'
EquipeMail.webhook_secret = "whsec_#{Base64.strict_encode64('secret of the test')}"
Rails.application.initialize!

ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table :invoices do |t|
    t.string :email_message_id, :email_status, :email_status_detail
    t.datetime :email_status_at
    t.timestamps
  end
end

class Invoice < ActiveRecord::Base
  include EquipeMail::DeliveryStatus
end

class ApplicationMailer < ActionMailer::Base
  include EquipeMail::Mailer

  default from: 'app@notify.equipe.com'

  def invoice(**headers)
    mail(subject: 'Invoice', body: 'Hi', **headers)
  end
end

class WebhooksController < ActionController::Base
  include EquipeMail::WebhooksController

  private

    def email_delivery(message_id)
      Invoice.find_by(email_message_id: message_id)
    end
end

Rails.application.routes.draw { resources :webhooks, only: :create }

require 'rails/test_help'

class ActiveSupport::TestCase
  teardown { restore_stubs }

  def stub_singleton_method(object, name, &replacement)
    singleton_stubs.push [ object, name, object.method(name) ]
    object.define_singleton_method(name, &replacement)
  end

  def restore_stubs
    singleton_stubs.reverse_each { |object, name, original| object.define_singleton_method(name, original) }
    singleton_stubs.clear
  end

  def singleton_stubs
    @singleton_stubs ||= []
  end

  def answers_of_resend(answers)
    sent = @sent = []
    stub_singleton_method(Resend::Emails, :send) do |params, **|
      sent << params
      answer = answers.shift
      answer.is_a?(Exception) ? raise(answer) : answer
    end
  end
end
