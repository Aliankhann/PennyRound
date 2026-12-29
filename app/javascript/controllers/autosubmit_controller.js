import { Controller } from "@hotwired/stimulus"

// Updates the slider labels at once, then submits the form after a short pause.
export default class extends Controller {
  static targets = ["output"]

  change(event) {
    const input = event.target
    const output = this.outputTargets.find((o) => o.dataset.for === input.id)
    if (output) output.textContent = `${input.dataset.prefix || ""}${input.value}${input.dataset.suffix || ""}`

    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.element.requestSubmit(), 150)
  }

  disconnect() {
    clearTimeout(this.timer)
  }
}
