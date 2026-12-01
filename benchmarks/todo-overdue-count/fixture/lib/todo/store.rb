# frozen_string_literal: true

module Todo
  # Everything the application remembers: people and their cards. It lives in
  # memory and can be written to, and read back from, one JSON file.
  class Store
    attr_reader :users, :cards

    def initialize
      @users = []
      @cards = []
    end

    def add_user(name:, email:)
      user = User.new(id: next_user_id, name: name, email: email)
      raise Invalid, user.errors.join(", ") unless user.valid?
      raise Invalid, "email_taken" if find_user_by_email(user.email)

      @users << user
      user
    end

    def find_user(id)
      @users.find { |user| user.id == id }
    end

    def find_user_by_email(email)
      normalized = User.normalize_email(email)
      @users.find { |user| user.email == normalized }
    end

    def add_card(card)
      raise Invalid, card.errors.join(", ") unless card.valid?
      raise Invalid, "owner_missing" unless find_user(card.owner_id)

      card.position = next_position
      @cards << card
      card
    end

    def find_card(token)
      @cards.find { |card| card.token == token }
    end

    def delete_card(card)
      @cards.delete(card)
    end

    # A person's cards: open ones first, then by due date (cards with no due
    # date last), then in the order they were created.
    def cards_for(user, status: nil)
      list = @cards.select { |card| card.owned_by?(user) }
      list = list.select { |card| card.status == status } if Card::STATUSES.include?(status)
      list.sort_by do |card|
        [card.open? ? 0 : 1, card.due_on.is_a?(Date) ? 0 : 1, card.due_on.is_a?(Date) ? card.due_on.jd : 0, card.position]
      end
    end

    def save(path)
      data = { "users" => @users.map(&:to_h), "cards" => @cards.map(&:to_h) }
      File.write(path, "#{JSON.pretty_generate(data)}\n")
    end

    def self.load(path)
      data = JSON.parse(File.read(path))
      store = new
      data.fetch("users").each { |hash| store.users << User.from_h(hash) }
      data.fetch("cards").each { |hash| store.cards << Card.from_h(hash) }
      store
    end

    private

    def next_user_id
      (@users.map(&:id).max || 0) + 1
    end

    def next_position
      (@cards.map(&:position).max || 0) + 1
    end
  end
end
