class AddSplitToEntries < ActiveRecord::Migration[7.2]
  def change
    add_column :entries, :split, :boolean, default: false, null: false
    add_index :entries, :split, where: "split = true"
  end
end
