import { Controller } from "@hotwired/stimulus";

// Basic functionality to filter a list based on a provided text attribute.
export default class extends Controller {
  static targets = ["input", "list", "emptyMessage"];
  static values = { debounce: { type: Number, default: 0 } };

  connect() {
    if (this.inputTarget.offsetParent !== null) {
      this.inputTarget.focus();
    }
  }

  disconnect() {
    clearTimeout(this.timeout);
  }

  filter() {
    clearTimeout(this.timeout);

    if (this.debounceValue > 0) {
      this.timeout = setTimeout(() => this.performFilter(), this.debounceValue);
      return;
    }

    this.performFilter();
  }

  performFilter() {
    const filterValue = this.inputTarget.value.toLowerCase();
    const items = this.listTarget.querySelectorAll(".filterable-item");
    let noMatchFound = true;

    if (this.hasEmptyMessageTarget) {
      this.emptyMessageTarget.classList.add("hidden");
    }

    items.forEach((item) => {
      const text = item.getAttribute("data-filter-name").toLowerCase();
      const shouldDisplay = text.includes(filterValue);
      item.style.display = shouldDisplay ? "" : "none";

      if (shouldDisplay) {
        noMatchFound = false;
      }
    });

    if (noMatchFound && this.hasEmptyMessageTarget) {
      this.emptyMessageTarget.classList.remove("hidden");
    }
  }
}
