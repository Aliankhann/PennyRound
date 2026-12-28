import { Controller } from "@hotwired/stimulus"

// Lives on a turbo-frame. Reloads it while the content has a "marker" target
// (a sweep is eligible) and stops as soon as a reload comes back without one.
export default class extends Controller {
  static targets = ["marker"]
  static values = { url: String, interval: { type: Number, default: 2000 }, limit: { type: Number, default: 30 } }

  markerTargetConnected() {
    this.start()
  }

  disconnect() {
    this.stop()
  }

  start() {
    if (this.timer) return

    this.attempts = 0
    this.timer = setInterval(() => this.tick(), this.intervalValue)
  }

  stop() {
    clearInterval(this.timer)
    this.timer = null
  }

  tick() {
    if (!this.hasMarkerTarget) return this.stop()
    if (this.element.hasAttribute("busy")) return
    if (this.attempts >= this.limitValue) return this.giveUp()

    this.attempts += 1
    if (this.element.src) {
      this.element.reload()
    } else {
      this.element.src = this.urlValue
    }
  }

  // Keeps the timer handle so later renders of the same marker don't restart the count.
  giveUp() {
    clearInterval(this.timer)
    this.markerTarget.textContent = "The sweep is taking longer than usual. Refresh the page to check again."
  }

  // A reload that lands somewhere else (signed out, for example) becomes a full visit.
  missing(event) {
    event.preventDefault()
    this.stop()
    event.detail.visit(event.detail.response)
  }
}
