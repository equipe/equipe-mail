require 'test_helper'

class MailerTest < ActionMailer::TestCase
  include ActiveJob::TestHelper

  test 'what is not an address is dropped from to, cc and bcc' do
    mail = ApplicationMailer.invoice(to: 'kelly@example.com; call me', cc: [ 'mum@example.com', 'mum' ], bcc: 'www.example.com')

    assert_equal [ 'kelly@example.com' ], mail.to
    assert_equal [ 'mum@example.com' ], mail.cc
    assert_nil mail.bcc
  end

  test 'an address field named by a string is read the same way' do
    assert_equal [ 'kelly@example.com' ], ApplicationMailer.invoice('to' => 'kelly@example.com; call me').to
  end

  test 'what was left out is logged' do
    log = StringIO.new
    ApplicationMailer.logger = Logger.new(log)

    ApplicationMailer.invoice(to: 'kelly@example.com; call me', cc: [ 'mum@example.com', 'mum' ]).message
    ApplicationMailer.invoice(to: 'kelly@example.com').message

    assert_equal 1, log.string.lines.size
    assert_match(/left out call, me, mum$/, log.string)
  ensure
    ApplicationMailer.logger = Rails.logger
  end

  test 'an answer goes to the sender when the reply-to holds no address, and to the one it names otherwise' do
    assert_nil ApplicationMailer.invoice(to: 'kelly@example.com', reply_to: 'call the office').reply_to
    assert_nil ApplicationMailer.invoice(to: 'kelly@example.com', reply_to: nil).reply_to
    assert_equal [ 'office@club.example' ], ApplicationMailer.invoice(to: 'kelly@example.com', reply_to: 'Office <office@club.example>').reply_to
  end

  test "an app's default reply-to stands when a mail's own holds no address" do
    mailer = Class.new(ApplicationMailer) { default reply_to: 'support@equipe.com' }

    assert_equal [ 'support@equipe.com' ], mailer.invoice(to: 'kelly@example.com', reply_to: 'call the office').reply_to
    assert_equal [ 'office@club.example' ], mailer.invoice(to: 'kelly@example.com', reply_to: 'office@club.example').reply_to
  end

  test 'the record a mail is tracked by gets the id the mail went out with, and loses the status of its last mail' do
    invoice = Invoice.create!(email_message_id: 'old', email_status: 'bounced', email_status_at: Time.current, email_status_detail: 'gone')

    mail = ApplicationMailer.with(tracked_by: invoice).invoice(to: 'kelly@example.com').deliver_now

    assert_equal [ mail.message_id, nil, nil, nil ], invoice.reload.values_at(:email_message_id, :email_status, :email_status_at, :email_status_detail)
  end

  test 'the delivery job gives its mail its own id as key' do
    key = nil
    ApplicationMailer.invoice(to: 'kelly@example.com').deliver_later
    stub_singleton_method(ApplicationMailer, :deliver_mail) { |*| key = ActiveSupport::IsolatedExecutionState[:equipe_mail_idempotency_key] }

    perform_enqueued_jobs(only: EquipeMail::DeliveryJob)

    assert_match(/\A\h{8}-/, key)
    assert_nil ActiveSupport::IsolatedExecutionState[:equipe_mail_idempotency_key]
  end

  test 'deliver_later tries again when resend is unavailable or the network fails, not when resend refuses the mail or the quota is used up' do
    assert_enqueued_with(job: EquipeMail::DeliveryJob) { ApplicationMailer.invoice(to: 'kelly@example.com').deliver_later }

    [ EquipeMail::Unavailable.new('Oops', 500), Net::ReadTimeout.new ].each do |fault|
      stub_singleton_method(ApplicationMailer, :deliver_mail) { |*| raise fault }
      perform_enqueued_jobs(only: EquipeMail::DeliveryJob)
      assert_enqueued_jobs 1, only: EquipeMail::DeliveryJob
      restore_stubs
    end

    [ Resend::Error::InvalidRequestError.new('No', 422), Resend::Error::RateLimitExceededError.new('Used up', 429, {}, name: 'daily_quota_exceeded') ].each do |refusal|
      ApplicationMailer.invoice(to: 'kelly@example.com').deliver_later if enqueued_jobs.empty?
      stub_singleton_method(ApplicationMailer, :deliver_mail) { |*| raise refusal }

      assert_raises(refusal.class) { perform_enqueued_jobs(only: EquipeMail::DeliveryJob) }
      assert_no_enqueued_jobs
      restore_stubs
    end
  end
end
