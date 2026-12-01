# frozen_string_literal: true

require "date"
require "erb"
require "json"
require "securerandom"

# Cardlist: a small to-do application. Each person keeps a list of cards.
module Todo
  class Invalid < StandardError; end
end

require_relative "todo/texts"
require_relative "todo/user"
require_relative "todo/card"
require_relative "todo/store"
require_relative "todo/view"
require_relative "todo/app"
