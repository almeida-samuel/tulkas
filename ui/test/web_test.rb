# Run in the image: see ui/README.md
require "fileutils"
require "minitest/autorun"
require "rack/test"
require "tmpdir"
require_relative "../lib/access"
require_relative "../lib/app"
require_relative "../lib/host_requests"
require_relative "../lib/workspace"

module SampleCase
  include Rack::Test::Methods

  ID = "20261201120000-sample-case"

  def app = Tulkas::App

  def setup
    @state = Dir.mktmpdir
    @root = add_repository("shop", "/home/sam/shop")
    app.set :workspace, workspace
    header "Host", "localhost"
  end

  def teardown = FileUtils.remove_entry(@state)

  def write(name, content, folder: "docs/tulkas/cases/#{ID}")
    file = File.join(@root, folder, name)
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, content.is_a?(String) ? content : JSON.generate(content))
  end

  def add_repository(name, path)
    files = File.join(@state, "repositories", name, "files")
    FileUtils.mkdir_p(files)
    File.write(File.join(@state, "repositories", name, "path"), path)
    files
  end

  def add_sessions(*sessions)
    File.write(File.join(@state, "sessions.json"), JSON.generate(sessions))
  end

  def workspace = Tulkas::Workspace.new(@state, home: "/home/sam")

  def the_case = workspace.find("shop").find(ID)

end

class WebTest < Minitest::Test
  include SampleCase

  def test_every_repository_is_listed_with_its_sessions
    add_repository("lab", "/home/sam/lab")
    add_sessions({name: "Fix the cart", status: "busy", cwd: "/home/sam/shop/app"}, {name: "Elsewhere", status: "idle", cwd: "/home/sam/shop-two"})
    get "/"
    assert_includes last_response.body, "~/shop"
    assert_includes last_response.body, "~/lab"
    assert_includes last_response.body, "Fix the cart"
    refute_includes last_response.body, "Elsewhere"
    assert_equal ["shop", "lab"], workspace.repositories.map(&:name)
  end

  def test_repository_waiting_for_the_operator_comes_first
    add_repository("lab", "/home/sam/lab")
    add_sessions({name: "Lab", status: "busy", cwd: "/home/sam/lab"})
    write "tasks.json", [{id: "T001", role: "operator", type: "human", status: "awaiting-human"}]
    assert_equal ["shop", "lab"], workspace.repositories.map(&:name)
  end

  def test_a_case_session_waits_only_while_the_repository_has_an_open_case
    add_sessions({id: "abc", name: "Tulkas: Fix the cart", kind: "background", state: "blocked", cwd: "/home/sam/shop"},
      {id: "def", name: "Mine", kind: "background", state: "blocked", cwd: "/home/sam/shop"})
    assert_equal %w[idle waiting-for-you], workspace.find("shop").sessions.map(&:status)
    write "tasks.json", [{id: "T001", role: "maker", type: "work", status: "running"}]
    assert_equal %w[waiting-for-you waiting-for-you], workspace.find("shop").sessions.map(&:status)
  end

  def test_nothing_running
    FileUtils.rm_r(File.join(@state, "repositories", "shop"))
    get "/"
    assert_includes last_response.body, "No Claude Code session is running"
  end

  def test_repository_without_cases
    get "/shop"
    assert last_response.ok?
    assert_includes last_response.body, "no cases yet"
    get "/unknown"
    assert_equal 404, last_response.status
  end

  def test_pending_human_request_shows_what_was_asked
    write "tasks.json", [
      {id: "T001", role: "lead", type: "work", parent: nil, status: "waiting"},
      {id: "T002", role: "operator", type: "human", parent: "T001", status: "awaiting-human", human_request: "HR-001"}
    ]
    write "tasks/T001.json", {task_id: "T001", response: {human_requests: [{kind: "approval", what: "Approve the plan"}]}}

    assert_equal "waiting-for-you", the_case.status
    get "/shop/cases/#{ID}"
    assert_includes last_response.body, "Approve the plan"
  end

  def test_case_response_waits_until_it_is_answered
    write "tasks.json", [{id: "T001", role: "lead", type: "work", status: "completed"}]
    sent = %({"ts":"2026-12-01T12:00:00Z","type":"case-response","task_id":"T001","data":{"type":"deliverable","summary":"Done"}}\n)
    write "events.jsonl", sent
    assert_equal "waiting-for-you", the_case.status

    write "events.jsonl", sent + %({"ts":"2026-12-01T12:01:00Z","type":"human-response","data":{}}\n)
    assert_equal "idle", the_case.status
  end

  def test_events_that_name_their_type_event
    write "events.jsonl", %({"ts":"2026-12-01T12:00:00Z","event":"case-closed","data":{}}\n)
    assert_equal "closed", the_case.status
  end

  def test_closed_case_keeps_its_folded_tasks
    write "metadata.json", {closed_at: "2026-12-01T13:00:00Z", closure: {reason: "delivered"}}
    write "tasks.json", [{id: "T001", role: "lead", status: "completed", input: {goal: "Folded input"}}]
    assert_equal "closed", the_case.status
    get "/shop/cases/#{ID}/tasks/T001"
    assert_includes last_response.body, "Folded input"
  end

  def test_cleared_cases_leave_the_menu_but_not_their_repository
    write "metadata.json", {closed_at: "2026-12-01T12:00:00Z"}
    get "/"
    assert_includes last_response.body, "/shop/cases/#{ID}"
    assert_includes last_response.body, "Clear list"
    File.write(File.join(@state, "cleared"), "#{ID}\n")
    get "/"
    refute_includes last_response.body, "/shop/cases/#{ID}"
    refute_includes last_response.body, "Clear list"
    assert_includes last_response.body, "No open cases."
    get "/shop"
    assert_includes last_response.body, "/shop/cases/#{ID}"
  end

  def test_an_open_case_cannot_be_cleared
    write "tasks.json", [{id: "T001", role: "maker", type: "work", status: "running"}]
    File.write(File.join(@state, "cleared"), "#{ID}\n")
    get "/"
    assert_includes last_response.body, "/shop/cases/#{ID}"
  end

  def test_reads_cases_from_before_version_one
    write "tasks.json", {case_id: ID, tasks: [{id: "T001", role: "lead", status: "completed"}]}
    write "tasks/T001/output.json", {summary: "Old format"}
    get "/shop/cases/#{ID}/tasks/T001"
    assert_includes last_response.body, "Old format"
  end

  def test_the_case_own_worktree_wins_over_other_copies
    write "request.md", "checkout"
    write "request.md", "own", folder: ".tulkas/worktrees/#{ID}/docs/tulkas/cases/#{ID}"
    write "request.md", "stale", folder: ".tulkas/worktrees/another-case/docs/tulkas/cases/#{ID}"
    assert_equal "own", the_case.request
    assert_equal 1, workspace.find("shop").cases.size
  end

  def test_half_written_files_do_not_break_the_page
    write "tasks.json", %([{"id": "T0)
    write "events.jsonl", %({"ts":"2026-12-01T12:00:00Z","type":"case-opened"}\n{"ts":)
    Tulkas::App::VIEWS.each do |view|
      get "/shop/cases/#{ID}?view=#{view}"
      assert last_response.ok?, view
    end
  end

  def test_case_content_is_never_treated_as_html
    attack = "<script>alert(1)</script>"
    write "request.md", attack
    write "artifacts/plan.md", attack
    write "tasks.json", [{id: "T001", role: attack, type: attack, status: attack, input: {attack => attack}}]
    ["", "/tasks/T001", "/documents/artifacts/plan.md"].each do |path|
      get "/shop/cases/#{ID}#{path}"
      assert last_response.ok?, path
      refute_includes last_response.body, "<script>alert", path
    end
  end

  def test_documents_cannot_lead_outside_the_case
    write "secret.txt", "secret", folder: "."
    write "artifacts/plan.md", "plan"
    File.symlink(File.join(@root, "secret.txt"), File.join(@root, "docs/tulkas/cases", ID, "artifacts/link.txt"))
    ["artifacts/link.txt", "../../../../secret.txt", "..%2F..%2F..%2F..%2Fsecret.txt", "tasks.json"].each do |name|
      get "/shop/cases/#{ID}/documents/#{name}"
      refute_includes last_response.body, "secret\n", name
      assert_equal 404, last_response.status, name
    end
  end

  def test_other_host_names_are_refused
    header "Host", "evil.example"
    get "/"
    assert_equal 403, last_response.status
  end

  # --- Starting and answering cases

  Host = Struct.new(:calls, :result) do
    def start_case(repository, **options) = record(:start, repository.name, options)

    def answer_case(item, **options) = record(:answer, item.id, options)

    def chat(**options) = record(:chat, options)

    def new_chat = record(:new_chat)
    def clear_closed(items) = record(:clear_closed, items.map(&:id))

    def record(*call)
      calls << call
      result
    end
  end

  def host(ok: true, message: "")
    Host.new([], Tulkas::HostRequests::Result.new(ok:, message:)).tap { |host| app.set :host_requests, host }
  end

  def ask(**content)
    write "tasks.json", [
      {id: "T001", role: "lead", type: "work", status: "waiting"},
      {id: "T002", role: "operator", type: "human", parent: "T001", status: "awaiting-human", human_request: "HR-001"}
    ]
    write "tasks/T001.json", {response: {human_requests: [{kind: "judgment", what: "Which one?", **content}]}}
  end

  def opened_by(session, folder: "/home/sam/shop")
    openers = File.join(@state, "repositories/shop/openers")
    FileUtils.mkdir_p(openers)
    File.write(File.join(openers, "#{ID}.json"), JSON.generate(session:, folder:))
  end

  def session(**values)
    add_sessions({id: "abc", sessionId: "s1", name: "Runs it", kind: "background", cwd: "/home/sam/shop", **values})
  end

  def test_a_case_shows_the_command_that_opens_it_in_a_terminal
    write "tasks.json", []
    get "/shop/cases/#{ID}"
    refute_includes last_response.body, "data-copy"

    opened_by "s1"
    assert_equal "cd /home/sam/shop && claude --resume s1", the_case.terminal_command
    session(kind: "interactive")
    assert_equal "cd /home/sam/shop && claude --resume s1", the_case.terminal_command
    session(state: "blocked")
    assert_equal "cd /home/sam/shop && claude attach abc", the_case.terminal_command
    get "/shop/cases/#{ID}"
    assert_includes last_response.body, 'data-copy="cd /home/sam/shop &amp;&amp; claude attach abc"'
  end

  def test_the_terminal_command_quotes_its_folder
    write "tasks.json", []
    opened_by "s1", folder: "/home/sam/my shop; rm"
    assert_equal "cd /home/sam/my\\ shop\\;\\ rm && claude --resume s1", the_case.terminal_command
  end

  def chat(session: "c1", messages: [])
    FileUtils.mkdir_p(File.join(@state, "chat"))
    File.write(File.join(@state, "chat/session.json"), JSON.generate(session:)) if session
    File.write(File.join(@state, "chat/messages.json"), JSON.generate(messages))
  end

  def test_the_tulkas_conversation_starts_empty
    get "/-/tulkas"
    assert last_response.ok?
    assert_includes last_response.body, "What do you want to ask?"
    refute_includes last_response.body, "New conversation"
    assert_includes last_response.body, 'href="/-/tulkas" aria-label="Pray to Tulkas" title="Pray to Tulkas" aria-current="page"'
  end

  def test_the_tulkas_conversation_shows_its_messages_escaped
    chat messages: [{from: "you", text: "<b>Hi</b>", at: "2026-12-20T10:00:00Z"}, {from: "claude", text: "**Hello** <script>x</script>"},
      {from: "tool", text: "Tool output"}, {from: "claude", text: 7}]
    get "/-/tulkas"
    assert_includes last_response.body, "&lt;b&gt;Hi&lt;/b&gt;"
    assert_includes last_response.body, "<strong>Hello</strong>"
    refute_includes last_response.body, "<script>x"
    refute_includes last_response.body, "Tool output"
    assert_includes last_response.body, "New conversation"
  end

  def test_messages_of_an_earlier_conversation_are_not_shown
    chat session: nil, messages: [{from: "you", text: "Old question"}]
    get "/-/tulkas"
    refute_includes last_response.body, "Old question"
  end

  def test_the_tulkas_conversation_says_when_claude_is_answering_or_needs_a_permission
    chat messages: [{from: "you", text: "Hi"}]
    add_sessions({id: "abc", sessionId: "c1", name: "Tulkas: conversation", kind: "background", status: "busy", state: "working", cwd: "/home/sam/tulkas"})
    get "/-/tulkas"
    assert_includes last_response.body, "Claude is answering"
    add_sessions({id: "abc", sessionId: "c1", name: "Tulkas: conversation", kind: "background", waitingFor: "permission", cwd: "/home/sam/tulkas"})
    get "/-/tulkas"
    assert_includes last_response.body, "claude attach abc"
  end

  def test_a_message_and_a_new_conversation_go_to_the_host
    calls = host.calls
    post "/-/tulkas", message: " "
    assert_equal 422, last_response.status
    post "/-/tulkas", message: "How\r\ndo cases work? "
    assert_equal 303, last_response.status
    post "/-/tulkas/new"
    assert_equal 303, last_response.status
    assert_equal [[:chat, {text: "How\ndo cases work?"}], [:new_chat]], calls
  end

  def test_a_message_the_host_refused_is_kept
    host(ok: false, message: "Claude is still answering. Send this when it stops.")
    post "/-/tulkas", message: "Next question"
    assert_equal 422, last_response.status
    assert_includes last_response.body, "Claude is still answering"
    assert_includes last_response.body, "Next question</textarea>"
  end

  def test_clearing_sends_the_closed_cases_to_the_host
    calls = host.calls
    write "tasks.json", [{id: "T001", role: "maker", type: "work", status: "running"}]
    post "/-/closed/clear"
    assert_equal [303, []], [last_response.status, calls]
    write "metadata.json", {closed_at: "2026-12-01T12:00:00Z"}
    post "/-/closed/clear", {}, "HTTP_REFERER" => "http://localhost/shop"
    assert_equal [303, "http://localhost/shop"], [last_response.status, last_response["location"]]
    assert_equal [[:clear_closed, [ID]]], calls
    host(ok: false, message: "The list could not be cleared.")
    post "/-/closed/clear"
    assert_equal 422, last_response.status
    assert_includes last_response.body, "The list could not be cleared."
  end

  def test_a_new_case_goes_to_the_host
    File.write(File.join(@state, "contexts"), "lab\nstore\n")
    calls = host.calls
    post "/-/cases", request: "Fix\r\nit ", place: "shop store"
    assert_equal 303, last_response.status
    assert_equal [[:start, "shop", {context: "store", text: "Fix\nit"}]], calls
  end

  def test_a_case_that_cannot_start_says_why_and_keeps_the_text
    File.write(File.join(@state, "contexts"), "lab\n")
    host(ok: false, message: "Workspace not trusted.")
    post "/-/cases", request: "Fix it", place: "shop lab"
    assert_equal 422, last_response.status
    assert_includes last_response.body, "Workspace not trusted."
    assert_includes last_response.body, ">Fix it</textarea>"
  end

  def test_a_case_starts_only_in_a_listed_repository_with_a_deployed_context
    File.write(File.join(@state, "contexts"), "lab\n")
    calls = host.calls
    ["", "shop", "shop other", "unknown lab"].each do |place|
      post "/-/cases", request: "Fix it", place: place
      assert_equal 422, last_response.status, place
    end
    File.write(File.join(@state, "repositories/shop/context"), "lab")
    post "/-/cases", request: "Fix it", place: "shop"
    assert_equal 303, last_response.status
    assert_equal [:start, "shop", {context: nil, text: "Fix it"}], calls.last
    assert_equal 1, calls.size
  end

  def test_an_answer_goes_to_the_host_with_its_option_and_details
    ask options: [{option: "Plan A", consequence: "Slower"}]
    opened_by "s1"
    calls = host.calls
    get "/shop/cases/#{ID}"
    assert_includes last_response.body, %(value="Plan A")
    post "/shop/cases/#{ID}/answers", question: "HR-001", "choice-0" => ["Plan A", "Not offered"], answer: "Keep it small"
    assert_equal 303, last_response.status
    assert_equal "Operator's answer to HR-001 of case #{ID}:\n\nPlan A\n\nKeep it small", calls.first.last[:text]
  end

  def test_several_questions_are_answered_at_once
    ask questions: [
      {question: "Which color?", recommended: "B", options: [{option: "A. Red"}, {option: "B. Blue", consequence: "Calmer"}]},
      {question: "Which days?", multiple: true, options: ["Monday", "Friday"]}
    ], options: [{option: "All recommended"}]
    opened_by "s1"
    calls = host.calls
    get "/shop/cases/#{ID}"
    assert_equal 1, last_response.body.scan("<em>Recommended</em>").size
    assert_includes last_response.body, %(type="checkbox" name="choice-2[]" value="Friday")
    post "/shop/cases/#{ID}/answers", question: "HR-001", "choice-1" => ["B. Blue"], "choice-2" => %w[Monday Friday]
    assert_equal "Operator's answer to HR-001 of case #{ID}:\n\nWhich color?\n- B. Blue\n\nWhich days?\n- Monday\n- Friday", calls.first.last[:text]
  end

  def test_an_answer_that_was_not_sent_stays_on_the_page
    ask options: ["Plan A", "Plan B"]
    opened_by "s1"
    host(ok: false, message: "Still working.")
    post "/shop/cases/#{ID}/answers", question: "HR-001", "choice-0" => ["Plan B"], answer: "Soon"
    assert_equal 422, last_response.status
    assert_includes last_response.body, %(value="Plan B" checked)
    assert_includes last_response.body, ">Soon</textarea>"
  end

  def test_empty_and_outdated_answers_are_refused
    ask
    opened_by "s1"
    calls = host.calls
    post "/shop/cases/#{ID}/answers", question: "HR-001", answer: " "
    assert_equal 422, last_response.status
    post "/shop/cases/#{ID}/answers", question: "HR-999", answer: "Yes"
    assert_equal 422, last_response.status
    assert_empty calls
  end

  def test_the_answer_form_always_appears_and_says_when_it_can_be_sent
    ask
    get "/shop/cases/#{ID}"
    assert_includes last_response.body, "data-sendable", "unknown session"
    assert_includes last_response.body, "starts a new one"

    opened_by "s1"
    {
      {status: "idle", state: "blocked"} => true,
      {status: "busy", state: "working"} => false,
      {status: "busy", state: "running"} => false,
      {status: "busy", state: "done"} => true,
      {status: "busy", state: "blocked"} => true,
      {status: "busy", kind: "interactive"} => false,
      {status: "idle", state: "blocked", waitingFor: "permission"} => false,
      {status: "idle", kind: "interactive"} => true
    }.each do |values, sendable|
      session(**values)
      get "/shop/cases/#{ID}"
      assert_includes last_response.body, "Send answer", values.inspect
      assert_equal sendable, last_response.body.include?("data-sendable"), values.inspect
      assert_equal sendable && values[:kind] == "interactive", last_response.body.include?("end_terminal"), values.inspect
    end
  end

  def test_an_answer_waits_for_an_agent_that_still_runs
    ask
    write "tasks.json", JSON.parse(File.read(File.join(@root, "docs/tulkas/cases/#{ID}/tasks.json"))) + [{id: "T003", role: "maker", type: "work", status: "running"}]
    opened_by "s1"
    {{status: "busy", state: "blocked"} => false, {status: "idle", state: "blocked"} => true}.each do |values, sendable|
      session(**values)
      get "/shop/cases/#{ID}"
      assert_equal sendable, last_response.body.include?("data-sendable"), values.inspect
    end
  end

  def test_requests_are_files_the_host_answers
    folder = Dir.mktmpdir
    host = Thread.new do
      sleep 0.05 until (file = Dir.glob("#{folder}/*.json").first)
      content = JSON.parse(File.read(file))
      File.delete(file)
      File.write("#{folder}/results.tmp", JSON.generate(ok: true, message: content["text"]))
      FileUtils.mkdir_p("#{folder}/results")
      File.rename("#{folder}/results.tmp", "#{folder}/results/#{File.basename(file)}")
    end
    result = Tulkas::HostRequests.new(requests: folder, results: "#{folder}/results").start_case(workspace.find("shop"), context: nil, text: "Hi")
    assert_equal [true, "Hi"], [result.ok, result.message]
  ensure
    host.join
    FileUtils.remove_entry(folder)
  end
end

class TeamTest < Minitest::Test
  include SampleCase

  def role(id, kind, reports_to, status: "active", context: "lab")
    name = id.split("-").map(&:capitalize).join(" ")
    folder = File.join(@state, "teams", "lab")
    FileUtils.mkdir_p(folder)
    File.write(File.join(folder, "#{context}-#{id}.md"), <<~ROLE)
      ---
      description: #{name} (#{kind}) of the #{context} context.
      ---

      You fill the role **`#{id}`** (#{kind}) in the **`#{context}`** context.

      | | |
      |---|---|
      | **ID** | `#{id}` |
      | **Kind** | #{kind.capitalize} |
      | **Status** | #{status} |
      | **Unit** | [#{name} unit](x.md) (entry unit) |
      | **Reporting line** | #{reports_to}. |

      ## Mission

      Mission of #{id}.

      ## Scope
    ROLE
  end

  def setup
    super
    File.write(File.join(@state, "contexts"), "lab\n")
    role "boss", "unit orchestrator", "Operator"
    role "aide", "unit orchestrator", "Operator"
    role "maker", "specialist", "Boss"
    role "tester", "specialist", "Aide"
    role "sleeper", "specialist", "Boss", status: "inactive"
    role "supplier", "external party", "—"
    role "stranger", "specialist", "Boss", context: "lab-two"
    File.write(File.join(@state, "teams/lab/organization.md"), "Aide first.\n```mermaid\nBoss --- Maker\nAide --- Tester\n```")
    write "metadata.json", {context: "lab"}
  end

  def tree = Tulkas::AgentTree.new(workspace.team("lab"), the_case)

  def states(tree) = [tree.operator, *tree.units.flat_map { |unit| [unit.lead, *unit.people] }, *tree.outside].to_h { |agent| [agent.id, agent.state] }

  def test_the_team_follows_the_role_files
    team = workspace.team("lab")
    assert_equal({"boss" => ["maker"], "aide" => ["tester"]}, team.units.to_h { |unit| [unit.lead.id, unit.people.map(&:id)] })
    assert_equal ["Boss unit", "Mission of boss."], [team.units.first.lead.unit, team.units.first.lead.mission]
    assert_nil workspace.team("../lab")
  end

  def test_each_agent_shows_what_it_is_doing
    write "tasks.json", [
      {id: "T001", role: "boss", type: "work", status: "waiting"},
      {id: "T002", role: "maker", type: "work", parent: "T001", status: "failed"},
      {id: "T003", role: "maker", type: "work", parent: "T001", status: "running"},
      {id: "T004", role: "supplier", type: "contract", parent: "T001", status: "completed"},
      {id: "T005", role: "night-guard", type: "human", parent: "T001", status: "completed"}
    ]
    assert_equal({"operator" => "free", "boss" => "waiting", "maker" => "working", "supplier" => "done", "night-guard" => "done"}, states(tree))
    assert_equal ["Aide unit"], tree.absent
    get "/shop/cases/#{ID}"
    assert_includes last_response.body, "Maker is working"
    assert_includes last_response.body, "Mission of maker."
  end

  def test_the_agent_that_asked_is_marked
    write "tasks.json", [
      {id: "T001", role: "boss", type: "work", status: "waiting"},
      {id: "T002", role: "operator", type: "human", parent: "T001", status: "awaiting-human"}
    ]
    assert_equal ["your-turn", "asked"], states(tree).values_at("operator", "boss")
    write "metadata.json", {context: "lab", closed_at: "2026-12-01T13:00:00Z"}
    assert_equal ["done", "stopped"], states(tree).values_at("operator", "boss")
  end

  def test_how_it_works_shows_the_team
    get "/-/how-it-works"
    assert_includes last_response.body, "Supplier"
    refute_includes last_response.body, "Sleeper"
  end

  def context_use(content)
    File.write(File.join(@state, "repositories/shop/context"), "lab")   # both are there when a repository sets its context
    folder = File.join(@state, "repositories/shop/context-use")
    FileUtils.mkdir_p(folder)
    File.write(File.join(folder, "#{ID}.json"), content.is_a?(String) ? content : JSON.generate(content))
  end

  def test_context_windows_come_from_the_model
    assert_equal 1_000_000, Tulkas::ContextUse.window("claude-opus-5-5")
    assert_equal 1_000_000, Tulkas::ContextUse.window("claude-sonnet-4-6")
    assert_equal 200_000, Tulkas::ContextUse.window("claude-sonnet-4-5-20250929")
    assert_equal 1_000_000, Tulkas::ContextUse.window("claude-sonnet-4-5[1m]")
    assert_nil Tulkas::ContextUse.window("some-other-model")
  end

  def test_an_agent_over_the_context_limit_is_marked
    write "tasks.json", [
      {id: "T001", role: "boss", type: "work", status: "waiting"},
      {id: "T002", role: "maker", type: "work", parent: "T001", status: "completed"},
      {id: "T003", role: "maker", type: "work", parent: "T001", status: "running"}
    ]
    context_use(dispatcher: {model: "claude-opus-5-5", now: 200_000, peak: 400_000},
      agents: [{agent: "a1", role: "lab-boss", task: "T001", model: "claude-opus-5-5", now: 90_000, peak: 100_000},
        {agent: "a2", role: "lab-maker", task: "T002", model: "claude-sonnet-5-5", now: 650_000, peak: 650_000},
        {agent: "a3", role: "lab-maker", task: "T003", model: "unknown-model", now: 5_000, peak: 5_000}])
    assert_in_delta 0.65, tree.units.first.people.first.context.share
    get "/shop/cases/#{ID}"
    body = last_response.body
    assert_includes body, "Context window over 60%:"
    assert_includes body, "Maker (T002), 65%"
    refute_includes body, "the dispatcher, 40%"
    assert_includes body, "Dispatcher: at most 40% of 1,000,000 tokens, 20% now"
    assert_includes body, "agent is-working is-full"
    assert_includes body, "10% context"
    assert_includes body, "5,000 tokens of context"
    get "/shop/cases/#{ID}/tasks/T002"
    assert_includes last_response.body, "At most 65% of 1,000,000 tokens"
    get "/shop"
    assert_includes last_response.body, "context over 60%"
  end

  def test_no_context_use_shows_nothing
    write "tasks.json", [{id: "T001", role: "boss", type: "work", status: "running"}]
    get "/shop/cases/#{ID}"
    refute_includes last_response.body, "Context window"
    context_use("{not json")
    get "/shop/cases/#{ID}"
    assert last_response.ok?
    refute_includes last_response.body, "Context window"
  end
end

class AccessTest < Minitest::Test
  include Rack::Test::Methods

  def app = Tulkas::Access.new(->(_) { [200, {}, ["inside"]] }, key: "secret")

  def setup = header("Host", "127.0.0.1:4747")

  def test_only_the_key_opens_the_page_and_the_browser_remembers_it
    get "/"
    assert_equal 403, last_response.status
    get "/?key=wrong"
    assert_equal 403, last_response.status
    get "/?key=secret"
    assert_equal "/", last_response["location"]
    assert_match(/httponly/i, last_response["set-cookie"])
    assert_match(/samesite=strict/i, last_response["set-cookie"])
    get "/", {}, "HTTP_COOKIE" => "tulkas_key=secret"
    assert_equal "inside", last_response.body
  end

  def test_other_sites_cannot_send_forms
    [nil, "null", "http://evil.example", "http://127.0.0.1:3000"].each do |origin|
      post "/shop/cases", {}, {"HTTP_COOKIE" => "tulkas_key=secret", "HTTP_ORIGIN" => origin}.compact
      assert_equal 403, last_response.status, origin.inspect
    end
    post "/shop/cases", {}, "HTTP_COOKIE" => "tulkas_key=secret", "HTTP_ORIGIN" => "http://127.0.0.1:4747"
    assert_equal "inside", last_response.body
  end

  def test_a_tunnel_signs_in_and_sends_forms_over_https
    header "Host", "example.ngrok.io"
    tunnel = {"HTTP_X_FORWARDED_PROTO" => "https", "HTTP_X_FORWARDED_HOST" => "example.ngrok.io"}
    get "/?key=secret", {}, tunnel
    assert_match(/secure/i, last_response["set-cookie"])
    clear_cookies
    post "/-/cases", {}, tunnel.merge("HTTP_COOKIE" => "tulkas_key=secret", "HTTP_ORIGIN" => "https://example.ngrok.io")
    assert_equal "inside", last_response.body
    post "/-/cases", {}, tunnel.merge("HTTP_COOKIE" => "tulkas_key=secret", "HTTP_ORIGIN" => "https://evil.example")
    assert_equal 403, last_response.status
  end

  def test_localhost_moves_to_the_address_that_keeps_the_key
    header "Host", "localhost:4747"
    get "/shop?view=tasks"
    assert_equal "http://127.0.0.1:4747/shop?view=tasks", last_response["location"]
  end
end
