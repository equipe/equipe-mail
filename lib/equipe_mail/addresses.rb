require 'mail'
require 'uri'

module EquipeMail
  module Addresses
    def self.valid(addresses)
      entries(addresses).select { valid?(it) }.uniq
    end

    def self.unreadable(addresses)
      entries(addresses).reject { it.blank? || valid?(it) }.uniq
    end

    def self.valid?(address)
      address = address.to_s

      address.match?(URI::MailTo::EMAIL_REGEXP) && address.rpartition('@').last.include?('.')
    end

    def self.entries(addresses)
      Array.wrap(addresses).flat_map { it.to_s.split(/[;\n]/) }.flat_map { read(it) }
    end
    private_class_method :entries

    def self.read(entry)
      Mail::AddressList.new(entry).addresses.map { it.address.to_s }
    rescue Mail::Field::ParseError
      entry.split(/[,\s]+/).map { it.delete('<>') }
    end
    private_class_method :read
  end
end
