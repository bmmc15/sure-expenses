class AddSplitFieldsToImportsAndRows < ActiveRecord::Migration[7.2]
  def change
    add_column :imports, :split_col_label, :string
    add_column :imports, :paid_amount_col_label, :string

    add_column :import_rows, :split, :string
    add_column :import_rows, :paid_amount, :string
  end
end
