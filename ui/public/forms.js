// A live refresh must not erase what someone is typing: a form with unsent changes is left as it is.
// It is still removed when the page no longer has it.
const changed = (form) =>
  [...form.querySelectorAll("textarea, input")].some((field) => field.value !== field.defaultValue || field.checked !== field.defaultChecked)

addEventListener("turbo:before-morph-element", (event) => {
  if (event.target.matches("form") && event.detail.newElement && changed(event.target)) event.preventDefault()
})

addEventListener("turbo:submit-end", (event) => {
  if (event.detail.success) event.target.reset()
})
