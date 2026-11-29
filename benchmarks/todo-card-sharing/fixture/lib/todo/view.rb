# frozen_string_literal: true

module Todo
  # Renders one page: a template from views/ inside the shared layout.
  class View
    DIRECTORY = File.expand_path("views", __dir__)
    TEMPLATES = Hash.new do |cache, name|
      cache[name] = ERB.new(File.read(File.join(DIRECTORY, "#{name}.erb")), trim_mode: "-")
    end

    def self.render(template, **locals)
      page = new(**locals)
      page.instance_variable_set(:@content, page.evaluate(template))
      page.evaluate(:layout)
    end

    def initialize(**locals)
      locals.each { |name, value| instance_variable_set("@#{name}", value) }
    end

    def evaluate(template)
      TEMPLATES[template.to_s].result(binding)
    end

    private

    def h(value)
      ERB::Util.html_escape(value.to_s)
    end

    def t(key, **values)
      Texts.t(key, **values)
    end
  end
end
