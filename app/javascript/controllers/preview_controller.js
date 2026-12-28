import { Controller } from "@hotwired/stimulus"

// Display-only hint. The server parses the amount and owns the real round-up.
// Integer math only, so no floating point drift.
export default class extends Controller {
  static targets = ["amount", "output"]
  static values = { multiplier: Number }

  connect() {
    this.fallback = this.outputTarget.textContent
    this.update()
  }

  update() {
    const match = this.amountTarget.value.trim().match(/^(\d*)(?:\.(\d{1,2}))?$/)
    const cents = match && (match[1] || match[2])
      ? Number(match[1] || 0) * 100 + Number((match[2] || "").padEnd(2, "0"))
      : 0

    if (cents <= 0) {
      this.outputTarget.textContent = this.fallback
      return
    }

    const roundup = ((100 - cents % 100) % 100) * this.multiplierValue
    this.outputTarget.textContent = roundup === 0
      ? "Whole dollar: no round-up."
      : `Round-up preview: ${this.format(roundup)} (${this.multiplierValue}x)`
  }

  format(cents) {
    return `$${Math.floor(cents / 100)}.${String(cents % 100).padStart(2, "0")}`
  }
}
