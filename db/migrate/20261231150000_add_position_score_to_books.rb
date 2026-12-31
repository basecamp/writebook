class AddPositionScoreToBooks < ActiveRecord::Migration[8.0]
  def up
    add_column :books, :position_score, :float, default: 0, null: false

    execute <<~SQL
      UPDATE books
      SET position_score = (
        SELECT COUNT(*)
        FROM books AS preceding
        WHERE preceding.title < books.title
          OR (preceding.title = books.title AND preceding.id <= books.id)
      )
    SQL
  end

  def down
    remove_column :books, :position_score
  end
end
