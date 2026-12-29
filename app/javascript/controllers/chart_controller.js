import { Controller } from "@hotwired/stimulus"

// Draws with Chartkick from data attributes, so no inline script is needed under the CSP.
export default class extends Controller {
  static values = { series: Array, colors: Array }

  connect() {
    if (!window.Chartkick) {
      this.element.textContent = "The chart could not be loaded."
      return
    }

    this.chart = new window.Chartkick.LineChart(this.element, this.seriesValue, {
      colors: this.colorsValue,
      prefix: "$",
      round: 2,
      zeros: true,
      thousands: ",",
      points: false,
      curve: false,
      library: { animation: false, interaction: { mode: "index", intersect: false } }
    })
  }

  disconnect() {
    this.chart?.destroy()
    delete window.Chartkick?.charts[this.chart?.element.id]
  }
}
