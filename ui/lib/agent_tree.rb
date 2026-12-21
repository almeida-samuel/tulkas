module Tulkas
  # A team drawn as a tree: the operator, the orchestrators, and their specialists. With a case,
  # each agent also shows what it is doing there and its latest tasks.
  class AgentTree
    # `context` is how full the fullest context of its tasks got, when known.
    Agent = Data.define(:id, :name, :state, :note, :about, :tasks, :earlier, :context) do
      # "Sales" and "Orchestrator": narrow screens show only the first part.
      def short_name = name.sub(/ (Orchestrator|Specialist)\z/, "")

      def suffix = name.delete_prefix(short_name)
    end
    Unit = Data.define(:lead, :people)

    OPERATOR = "operator"
    ABOUT_OPERATOR = "You open the case, answer what only a person can decide, and close it."
    LATEST_TASKS = 4
    NOTES = {
      "your-turn" => "Your turn", "asked" => "Asked you", "working" => "Working", "waiting" => "Waiting",
      "escalated" => "Escalated", "done" => "Done", "failed" => "Failed", "rejected" => "Sent back",
      "stopped" => "Stopped", "not-started" => "Not started", "free" => "Nothing to do"
    }.freeze

    attr_reader :operator, :top, :units, :outside, :absent

    def initialize(team, item = nil)
      @case = item
      @tasks = item ? item.tasks.group_by { |task| task["role"] } : {}
      @operator = build(OPERATOR, "You", "final decision", ABOUT_OPERATOR)
      @top = team.top && agent(team.top, "leads all units")

      units, others = team.units.partition { |unit| item.nil? || [unit.lead, *unit.people].any? { |role| @tasks.key?(role.id) } }
      @units = units.map { |unit| Unit.new(lead: agent(unit.lead, "orchestrator", "Leads #{unit.lead.unit}. "), people: unit.people.map { |role| agent(role, "specialist") }) }
      @absent = others.map { |unit| unit.lead.unit }
      @outside = outsiders(team)
    end

    def agents
      [operator, top, *units.flat_map { |unit| [unit.lead, *unit.people] }, *outside].compact
    end

    def name_of(role_id)
      agents.find { |agent| agent.id == role_id }&.name
    end

    # Names of the agents working right now.
    def working
      agents.select { |agent| agent.state == "working" }.map(&:name)
    end

    private

    # External parties, human roles, and any role the team no longer has.
    def outsiders(team)
      external = team.external.select { |role| @case.nil? || @tasks.key?(role.id) }.map { |role| agent(role, "external party") }
      unknown = @tasks.keys.compact.reject { |id| id == OPERATOR || team.name_of(id) }
      external + unknown.map { |id| build(id, id.to_s.tr("-", " ").split.map(&:capitalize).join(" "), "", "") }
    end

    def agent(role, note, about = "") = build(role.id, role.name, note, about + role.mission)

    def build(id, name, note, about)
      tasks = @tasks.fetch(id, [])
      state = state_of(id, tasks) if @case
      Agent.new(id:, name:, state: state || "role", note: NOTES.fetch(state, note), about:,
        tasks: tasks.last(LATEST_TASKS).reverse, earlier: [tasks.size - LATEST_TASKS, 0].max,
        context: @case&.context_use&.of_tasks(tasks.map { |task| task["id"] }))
    end

    def state_of(id, tasks)
      statuses = tasks.map { |task| task["status"] }
      if id == OPERATOR then operator_state
      elsif tasks.empty? then "not-started"
      elsif @case.closed? then statuses.intersect?(Case::UNFINISHED) ? "stopped" : "done"
      elsif @case.asked_by.include?(id) then "asked"
      elsif statuses.include?("running") then "working"
      elsif statuses.include?("escalated") then "escalated"
      elsif statuses.intersect?(Case::UNFINISHED) then "waiting"
      else {"failed" => "failed", "rejected" => "rejected"}.fetch(statuses.last, "done")
      end
    end

    def operator_state
      if @case.closed? then "done"
      else @case.questions.any? ? "your-turn" : "free"
      end
    end
  end
end
