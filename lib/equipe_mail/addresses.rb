require 'mail'
require 'uri'

module EquipeMail
  # Resend refuses the whole mail for one address it cannot read, so only what it reads is kept.
  module Addresses
    def self.valid(addresses)
      Array.wrap(addresses).flat_map { it.to_s.split(/[;\n]/) }.flat_map { read(it) }.select { valid?(it) }.uniq
    end

    def self.valid?(address)
      address.to_s.match?(URI::MailTo::EMAIL_REGEXP) && address.rpartition('@').last.include?('.')
    end

    def self.read(entry)
      Mail::AddressList.new(entry).addresses.map { it.address.to_s }
    rescue Mail::Field::ParseError
      entry.split(/[,\s]+/).map { it.delete('<>') }
    end
    private_class_method :read
  end
end
