// A live refresh must not erase what someone is typing or close what they opened: a form with
// unsent changes is left as it is. It is still removed when the page no longer has it.
const changed = (form) =>
  "unsent" in form.dataset || [...form.querySelectorAll("textarea, input")].some((field) => field.value !== field.defaultValue || field.checked !== field.defaultChecked)

addEventListener("turbo:before-morph-element", (event) => {
  if (event.target.matches("form") && event.detail.newElement && changed(event.target)) event.preventDefault()
})

addEventListener("turbo:before-morph-attribute", (event) => {
  if (event.target.matches("details") && event.detail.attributeName === "open") event.preventDefault()
})

addEventListener("turbo:submit-end", (event) => {
  if (event.detail.success) event.target.reset()
})

// An answer can be sent once it has a choice or some text.
const showProgress = (form) => {
  const questions = [...form.querySelectorAll("[data-question]")]
  const answered = questions.filter((question) => question.querySelector(":checked")).length
  const sendable = "sendable" in form.closest(".question").dataset
  form.querySelector("button").disabled = !sendable || (!form.querySelector(":checked") && !form.elements.answer.value.trim())
  form.querySelector("[role=status]").textContent = questions.length > 1 ? `${answered} of ${questions.length} answered` : ""
}
const showAllProgress = () => document.querySelectorAll(".answer-form").forEach(showProgress)

addEventListener("input", (event) => {
  const form = event.target.closest(".answer-form")
  if (form) showProgress(form)
})
for (const name of ["turbo:load", "turbo:render", "turbo:morph"]) addEventListener(name, showAllProgress)

// A chosen option is unchosen by choosing it again (by click or the space bar), so a radio choice can be taken back.
let wasChecked = null
const remember = (event) => {
  const radio = event.target.closest(".answer-form .option")?.querySelector("input[type=radio]")
  wasChecked = radio?.checked ? radio : null
}
addEventListener("pointerdown", remember)
addEventListener("keydown", (event) => { if (event.key === " ") remember(event); else wasChecked = null })
addEventListener("click", (event) => {
  if (!event.target.matches("input[type=radio]") || event.target !== wasChecked) return
  wasChecked = null
  event.target.checked = false
  event.target.dispatchEvent(new Event("input", { bubbles: true }))
})

// Copies the command that opens a case in a terminal.
addEventListener("click", async (event) => {
  const button = event.target.closest("[data-copy]")
  if (!button) return
  const status = button.parentElement.querySelector("[role=status]")
  try {
    await navigator.clipboard.writeText(button.dataset.copy)
    status.textContent = "Copied"
  } catch {
    status.textContent = "The browser didn't allow it. Select the command and copy it."
  }
  setTimeout(() => { status.textContent = "" }, 4000)
})

// The Tulkas conversation opens at its latest message, and follows new ones.
let shown = 0
const follow = () => {
  const count = document.querySelectorAll(".message").length
  if (count && count !== shown) document.getElementById("chat")?.scrollIntoView({ block: "end" })
  shown = count
}
for (const name of ["turbo:load", "turbo:render", "turbo:morph"]) addEventListener(name, follow)

// Safari ignores user-scalable=no, so pinch gestures are stopped here too.
for (const name of ["gesturestart", "gesturechange", "gestureend"]) addEventListener(name, (event) => event.preventDefault(), { passive: false })
