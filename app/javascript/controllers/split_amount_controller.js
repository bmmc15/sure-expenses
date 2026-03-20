import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["details", "formatted"];

  connect() {
    this.amountInput = this.element.querySelector('input[name$="[amount]"]');
    this.currencyInput = this.element.querySelector('select[name$="[currency]"]');
    this.splitInput = this.element.querySelector('input[name$="[split]"][type="checkbox"]');
    this.natureInput = this.element.querySelector('input[name$="[nature]"], select[name$="[nature]"]');
    this.boundRefresh = this.refresh.bind(this);

    this.amountInput?.addEventListener("input", this.boundRefresh);
    this.amountInput?.addEventListener("change", this.boundRefresh);
    this.currencyInput?.addEventListener("change", this.boundRefresh);
    this.splitInput?.addEventListener("change", this.boundRefresh);
    this.natureInput?.addEventListener("change", this.boundRefresh);

    this.refresh();
  }

  disconnect() {
    this.amountInput?.removeEventListener("input", this.boundRefresh);
    this.amountInput?.removeEventListener("change", this.boundRefresh);
    this.currencyInput?.removeEventListener("change", this.boundRefresh);
    this.splitInput?.removeEventListener("change", this.boundRefresh);
    this.natureInput?.removeEventListener("change", this.boundRefresh);
  }

  refresh() {
    const supportsSplit = this.supportsSplit();

    if (this.hasDetailsTarget) {
      this.detailsTargets.forEach((element) => {
        element.classList.toggle("hidden", !supportsSplit);
      });
    }

    if (!supportsSplit && this.splitInput) {
      this.splitInput.checked = false;
    }

    const rawAmount = Number.parseFloat(this.amountInput?.value || "0");
    const realAmount = Number.isFinite(rawAmount) ? rawAmount : 0;
    const paidAmount = supportsSplit && this.splitInput?.checked ? realAmount / 2 : realAmount;
    const currency = this.currencyInput?.value || "USD";
    const formattedAmount = this.formatMoney(paidAmount, currency);

    this.formattedTargets.forEach((element) => {
      element.textContent = formattedAmount;
    });
  }

  formatMoney(amount, currency) {
    try {
      return new Intl.NumberFormat(undefined, {
        style: "currency",
        currency,
      }).format(amount);
    } catch (_error) {
      return `${amount.toFixed(2)} ${currency}`;
    }
  }

  supportsSplit() {
    return this.natureInput?.value !== "inflow";
  }
}
