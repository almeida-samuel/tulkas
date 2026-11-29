# frozen_string_literal: true

require "minitest/autorun"
require "todo"

module Todo
  # Shared test data. Every test builds its own store; nothing is shared between tests.
  module TestData
    TODAY = Date.new(2026, 3, 10)

    def new_store
      @store = Store.new
      @ana = @store.add_user(name: "Ana Souza", email: "ana@example.com")
      @bruno = @store.add_user(name: "Bruno Lima", email: "bruno@example.com")
      @store
    end

    def new_card(owner, title: "Renew the passport", **attributes)
      @store.add_card(Card.new(owner_id: owner.id, title: title, **attributes))
    end
  end
end
