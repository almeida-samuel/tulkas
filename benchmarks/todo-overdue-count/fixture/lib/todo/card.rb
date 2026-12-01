# frozen_string_literal: true

module Todo
  # One thing to do. It belongs to the person who created it (its owner).
  class Card
    STATUSES = %w[open done].freeze
    TITLE_LIMIT = 120
    NOTES_LIMIT = 2000

    attr_reader :token, :owner_id, :title, :notes, :status, :due_on, :due_on_input
    attr_accessor :position

    def initialize(owner_id:, title:, notes: "", due_on: nil, status: "open", token: nil, position: 0)
      @token = token || SecureRandom.alphanumeric(16)
      @owner_id = owner_id
      @status = STATUSES.include?(status) ? status : "open"
      @position = position
      assign(title: title, notes: notes, due_on: due_on)
    end

    # Sets what a person typed in the card form. An unreadable due date is kept
    # as typed, so the form can show it again next to its error.
    def assign(title:, notes:, due_on:)
      @title = title.to_s.strip
      @notes = notes.to_s.strip
      @due_on_input = due_on.is_a?(Date) ? due_on.iso8601 : due_on.to_s.strip
      @due_on = parse_date(@due_on_input)
      self
    end

    def errors
      list = []
      list << :error_title_blank if title.empty?
      list << :error_title_too_long if title.length > TITLE_LIMIT
      list << :error_notes_too_long if notes.length > NOTES_LIMIT
      list << :error_due_on_invalid if due_on == :invalid
      list
    end

    def valid?
      errors.empty?
    end

    def open?
      status == "open"
    end

    def done?
      status == "done"
    end

    def complete!
      @status = "done"
    end

    def reopen!
      @status = "open"
    end

    def owned_by?(user)
      !user.nil? && owner_id == user.id
    end

    # A done card is never overdue, and a card is not overdue on its due day.
    def overdue?(today)
      open? && due_on.is_a?(Date) && due_on < today
    end

    def to_h
      {
        "token" => token, "owner_id" => owner_id, "title" => title, "notes" => notes,
        "status" => status, "due_on" => due_on.is_a?(Date) ? due_on.iso8601 : nil,
        "position" => position
      }
    end

    def self.from_h(hash)
      new(
        token: hash.fetch("token"), owner_id: hash.fetch("owner_id"), title: hash.fetch("title"),
        notes: hash["notes"], due_on: hash["due_on"], status: hash["status"],
        position: hash.fetch("position", 0)
      )
    end

    private

    def parse_date(input)
      return nil if input.empty?
      return :invalid unless input.match?(/\A\d{4}-\d{2}-\d{2}\z/)

      Date.iso8601(input)
    rescue Date::Error
      :invalid
    end
  end
end
