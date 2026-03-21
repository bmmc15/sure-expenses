class Import::Row < ApplicationRecord
  belongs_to :import, counter_cache: true

  TRUE_VALUES = %w[true 1 yes y].freeze
  FALSE_VALUES = %w[false 0 no n].freeze

  validates :amount, numericality: true, allow_blank: true
  validates :paid_amount, numericality: true, allow_blank: true
  validates :currency, presence: true

  validate :date_valid
  validate :required_columns
  validate :currency_is_valid
  validate :split_value_is_valid
  validate :paid_amount_is_consistent

  scope :ordered, -> { order(:id) }

  def tags_list
    if tags.blank?
      [ "" ]
    else
      tags.split("|").map(&:strip)
    end
  end

  def date_iso
    Date.strptime(date, import.date_format).iso8601
  end

  def split?
    TRUE_VALUES.include?(normalized_split_value)
  end

  def split_explicitly_disabled?
    split.present? && FALSE_VALUES.include?(normalized_split_value)
  end

  def split_enabled?
    return false if signed_amount.negative?
    return false if split_explicitly_disabled?

    split? || paid_amount.present?
  end

  def signed_amount
    if import.type == "TradeImport"
      price.to_d * apply_trade_signage_convention(qty.to_d)
    else
      apply_transaction_signage_convention(amount.to_d)
    end
  end

  def update_and_sync(params)
    assign_attributes(params)
    save!(validate: false)
    import.sync_mappings
  end

  private
    # In the Sure system, positive quantities == "inflows"
    def apply_trade_signage_convention(value)
      value * (import.signage_convention == "inflows_positive" ? 1 : -1)
    end

    # In the Sure system, positive amounts == "outflows", so we must reverse signage
    def apply_transaction_signage_convention(value)
      if import.amount_type_strategy == "signed_amount"
        value * (import.signage_convention == "inflows_positive" ? -1 : 1)
      elsif import.amount_type_strategy == "custom_column"
        legacy_identifier = import.amount_type_inflow_value
        selected_identifier =
          if import.amount_type_identifier_value.present?
            import.amount_type_identifier_value
          else
            legacy_identifier
          end

        inflow_treatment =
          if import.amount_type_inflow_value.in?(%w[inflows_positive inflows_negative])
            import.amount_type_inflow_value
          elsif import.signage_convention.in?(%w[inflows_positive inflows_negative])
            import.signage_convention
          else
            "inflows_positive"
          end

        if entity_type == selected_identifier
          value * (inflow_treatment == "inflows_positive" ? -1 : 1)
        else
          value * (inflow_treatment == "inflows_positive" ? 1 : -1)
        end
      else
        raise "Unknown amount type strategy for import: #{import.amount_type_strategy}"
      end
    end

    def required_columns
      import.required_column_keys.each do |required_key|
        errors.add(required_key, "is required") if self[required_key].blank?
      end
    end

    def date_valid
      return if date.blank?

      parsed_date = Date.strptime(date, import.date_format) rescue nil

      if parsed_date.nil?
        errors.add(:date, "must exactly match the format: #{import.date_format}")
        return
      end

      min_date = Entry.min_supported_date
      max_date = Date.current

      if parsed_date < min_date || parsed_date > max_date
        errors.add(:date, "must be between #{min_date} and #{max_date}")
      end
    end

    def currency_is_valid
      return true if currency.blank?

      begin
        Money::Currency.new(currency)
      rescue Money::Currency::UnknownCurrencyError
        errors.add(:currency, "is not a valid currency code")
      end
    end

    def split_value_is_valid
      return if split.blank?
      return if TRUE_VALUES.include?(normalized_split_value) || FALSE_VALUES.include?(normalized_split_value)

      errors.add(:split, "must be one of: true, false, yes, no, 1, or 0")
    end

    def paid_amount_is_consistent
      return unless import.is_a?(TransactionImport)

      if split? && signed_amount.negative?
        errors.add(:split, "is only supported for expenses")
      end

      return if paid_amount.blank?

      if signed_amount.negative?
        errors.add(:paid_amount, "is only supported for expenses")
        return
      end

      if split_explicitly_disabled?
        errors.add(:paid_amount, "cannot be present when split is disabled")
        return
      end

      expected_paid_amount = amount.to_d.abs / 2
      actual_paid_amount = paid_amount.to_d.abs

      if (expected_paid_amount - actual_paid_amount).abs > 0.01
        errors.add(:paid_amount, "must equal half of amount")
      end
    end

    def normalized_split_value
      split.to_s.strip.downcase
    end
end
