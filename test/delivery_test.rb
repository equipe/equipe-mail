require 'test_helper'

class DeliveryTest < ActiveSupport::TestCase
  class Delivery < EquipeMail::Delivery
    attr_reader :waits

    def sleep(seconds) = (@waits ||= []) << seconds.floor
  end

  setup do
    @delivery = Delivery.new({})
    @mail = Mail.new(from: 'app@notify.equipe.com', to: 'rider@example.com', subject: 'Invoice', body: 'Hi')
  end

  test 'a mail resend takes at once is sent once, without waiting' do
    answers_of_resend [ { id: 'abc' } ]

    @delivery.deliver!(@mail)

    assert_equal 1, @sent.size
    assert_equal [ 'rider@example.com' ], @sent.first[:to]
    assert_equal 'abc', @mail.message_id
    assert_nil @delivery.waits
  end

  test 'waits as long as resend says when over the rate limit, then sends the same mail' do
    answers_of_resend [ rate_limited(retry_after: 2), rate_limited(retry_after: 1), { id: 'abc' } ]

    @delivery.deliver!(@mail)

    assert_equal [ 2, 1 ], @delivery.waits
    assert_equal 3, @sent.size
    assert_equal 'abc', @mail.message_id
  end

  test 'waits a second when resend names no time' do
    answers_of_resend [ rate_limited(retry_after: nil), { id: 'abc' } ]

    @delivery.deliver!(@mail)

    assert_equal [ 1 ], @delivery.waits
  end

  test 'does not wait longer than ten seconds: the mail is unavailable, for the delivery job to try later' do
    answers_of_resend [ rate_limited(retry_after: 3600), { id: 'abc' } ]

    assert_raises(EquipeMail::Unavailable) { @delivery.deliver!(@mail) }
    assert_equal 1, @sent.size
    assert_nil @delivery.waits
  end

  test 'fails at once when the day or the month is used up, whatever wait resend names' do
    answers_of_resend [ rate_limited(retry_after: nil, name: 'daily_quota_exceeded'), { id: 'abc' } ]

    error = assert_raises(Resend::Error::RateLimitExceededError) { @delivery.deliver!(@mail) }
    assert_not_kind_of EquipeMail::Unavailable, error
    assert_equal 1, @sent.size
    assert_nil @delivery.waits
  end

  test 'an attachment goes to resend as base64, not as a number for each byte' do
    @mail.attachments['invoice.pdf'] = 'pdf'
    answers_of_resend [ { id: 'abc' } ]

    @delivery.deliver!(@mail)

    assert_equal [ { filename: 'invoice.pdf', content: Base64.strict_encode64('pdf') } ], @sent.first[:attachments]
  end

  test 'builds the mail with its attachments once, however many times it is sent' do
    @mail.attachments['invoice.pdf'] = 'pdf'
    answers_of_resend [ rate_limited(retry_after: 1), rate_limited(retry_after: 1), { id: 'abc' } ]

    @delivery.deliver!(@mail)

    assert_equal 1, @sent.map(&:object_id).uniq.size
    assert_equal [ 'invoice.pdf' ], @sent.first[:attachments].pluck(:filename)
  end

  test 'a mail changed and sent again goes out as it is now' do
    answers_of_resend [ { id: 'abc' }, { id: 'def' } ]

    @delivery.deliver!(@mail)
    @mail.subject = 'Reminder'
    @delivery.deliver!(@mail)

    assert_equal %w[Invoice Reminder], @sent.pluck(:subject)
  end

  test 'gives up after six refusals, as unavailable' do
    answers_of_resend Array.new(6) { rate_limited(retry_after: 1) }

    assert_raises(EquipeMail::Unavailable) { @delivery.deliver!(@mail) }
    assert_equal 6, @sent.size
    assert_equal 5, @delivery.waits.size
  end

  test 'a mail resend refuses for what it holds is raised as it is, at once' do
    answers_of_resend [ Resend::Error::InvalidRequestError.new('The from address is not verified', 422) ]

    error = assert_raises(Resend::Error::InvalidRequestError) { @delivery.deliver!(@mail) }
    assert_not_kind_of EquipeMail::Unavailable, error
    assert_equal 1, @sent.size
  end

  test 'a fault of resend itself is raised as unavailable, which the delivery job tries again' do
    [ Resend::Error::InternalServerError.new('Oops', 500), Resend::Error::ServerError.new('Bad gateway', 502), Resend::Error::InternalServerError.new('Resend API returned an unexpected response', nil) ].each do |fault|
      answers_of_resend [ fault ]

      error = assert_raises(EquipeMail::Unavailable) { Delivery.new({}).deliver!(@mail) }
      assert_equal [ fault.code ], [ error.code ]
    end
  end

  test 'every attempt of a delivery job sends the same key, so resend does not send a mail it already took' do
    answers_of_resend [ rate_limited(retry_after: 1), { id: 'abc' }, { id: 'abc' }, { id: 'def' } ]

    2.times { EquipeMail::Delivery.with_idempotency_key('job-1') { @delivery.deliver!(Mail.new(@mail.to_s)) } }
    @delivery.deliver!(Mail.new(@mail.to_s))

    assert_equal [ 'job-1', 'job-1', 'job-1', nil ], @keys
  end

  test 'a key the mail was given itself is kept' do
    answers_of_resend [ { id: 'abc' } ]
    @mail[:options] = { idempotency_key: 'invoice-121' }

    EquipeMail::Delivery.with_idempotency_key('job-1') { @delivery.deliver!(@mail) }

    assert_equal [ 'invoice-121' ], @keys
    assert_nil @sent.first[:headers]
  end

  test 'an earlier attempt that resend is still sending is unavailable, another one is a refusal' do
    answers_of_resend [ Resend::Error::ClientError.new('In progress', 409, {}, name: 'concurrent_idempotent_requests'), Resend::Error::ClientError.new('Differs', 409, {}, name: 'invalid_idempotent_request') ]

    assert_raises(EquipeMail::Unavailable) { @delivery.deliver!(@mail) }
    error = assert_raises(Resend::Error::ClientError) { @delivery.deliver!(@mail) }
    assert_not_kind_of EquipeMail::Unavailable, error
  end

  test 'action mailer knows the delivery method by name, and resend has the key' do
    assert_equal EquipeMail::Delivery, ActionMailer::Base.delivery_methods[:resend_with_retry]
    assert_equal 're_test', Resend.api_key
  end

  private

    def answers_of_resend(answers)
      sent, keys = @sent = [], @keys = []
      stub_singleton_method(Resend::Emails, :send) do |params, options: {}|
        sent << params
        keys << options[:idempotency_key]
        answer = answers.shift
        answer.is_a?(Exception) ? raise(answer) : answer
      end
    end

    def rate_limited(retry_after:, name: 'rate_limit_exceeded')
      Resend::Error::RateLimitExceededError.new('Too many requests', 429, { 'retry-after' => retry_after&.to_s }.compact, name: name)
    end
end
