module Tulkas
  # The agents of one context and who reports to whom, read from its deployed role files.
  class Team
    Role = Data.define(:id, :name, :kind, :unit, :reports_to, :mission)
    Unit = Data.define(:lead, :people)

    attr_reader :context, :top, :units, :external

    # nil when the context isn't deployed.
    def self.read(folder, context)
      roles = Dir.glob("#{folder}/*.md").filter_map { |file| role(File.read(file, encoding: "UTF-8").scrub, context) }
      new(context, roles, organization(folder)) if roles.any?
    rescue SystemCallError
      nil
    end

    def self.role(text, context)
      fields = text.scan(/^\| \*\*(.+?)\*\* \| (.*?) \|$/).to_h
      # Another context's name can start with this one's, and an inactive role is never assigned tasks.
      return unless text.include?("in the **`#{context}`** context") && fields["Kind"] && fields["Status"] != "inactive"

      id = fields["ID"].to_s.delete("`")
      Role.new(id:, name: text[/^description: (.+?) \(/, 1] || id.tr("-", " "), kind: fields["Kind"].downcase,
        unit: fields["Unit"].to_s.gsub(/\[(.+?)\]\(.*?\)/, '\1').sub(/ \(.*/, ""),
        reports_to: fields["Reporting line"].to_s.downcase.delete_suffix("."),
        mission: text[/^## Mission\n+(.+?)\n\n/m, 1].to_s)
    end
    private_class_method :role

    # The organization's diagram, which lists the roles in the order people expect.
    def self.organization(folder)
      text = File.read("#{folder}/organization.md", encoding: "UTF-8").scrub.downcase
      text[/```mermaid.*/m] || text
    rescue SystemCallError
      ""
    end
    private_class_method :organization

    def initialize(context, roles, order = "")
      @context = context
      roles = roles.sort_by { |role| [order.index(role.id.tr("-", " ")) || order.size, role.id] }
      @top = roles.find { |role| role.kind == "cross-unit orchestrator" }
      @external = roles.select { |role| role.kind == "external party" }
      specialists = roles.select { |role| role.kind == "specialist" }
      @units = roles.select { |role| role.kind == "unit orchestrator" }.map do |lead|
        names = [lead.name.downcase, lead.id.tr("-", " ")]
        Unit.new(lead:, people: specialists.select { |role| names.include?(role.reports_to) })
      end
    end

    def name_of(role_id)
      role = [top, *units.flat_map { |unit| [unit.lead, *unit.people] }, *external].compact.find { |item| item.id == role_id }
      role&.name
    end
  end
end
