# frozen_string_literal: true

module Todo
  # A person who uses the application. Signing in happens outside this code:
  # each request already carries the person who made it.
  class User
    attr_reader :id, :name, :email

    def self.normalize_email(email)
      email.to_s.strip.downcase
    end

    def initialize(id:, name:, email:)
      @id = id
      @name = name.to_s.strip
      @email = self.class.normalize_email(email)
    end

    def errors
      list = []
      list << :name_blank if name.empty?
      list << :email_invalid unless email.match?(/\A[^@\s]+@[^@\s]+\z/)
      list
    end

    def valid?
      errors.empty?
    end

    def to_h
      { "id" => id, "name" => name, "email" => email }
    end

    def self.from_h(hash)
      new(id: hash.fetch("id"), name: hash.fetch("name"), email: hash.fetch("email"))
    end
  end
end
