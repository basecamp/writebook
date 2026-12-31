require "test_helper"

class Books::MovesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
  end

  test "administrators can move books in the library" do
    post moves_books_path, params: { id: books(:manual).id, position: 0 }

    assert_response :no_content
    assert_equal [ books(:manual), books(:handbook) ], Book.ordered
  end

  test "administrators can move multiple books together" do
    extra_book = Book.create!(title: "Notes", slug: "notes")

    post moves_books_path, params: { id: [ books(:manual).id, extra_book.id ], position: 0 }

    assert_response :no_content
    assert_equal [ books(:manual), extra_book, books(:handbook) ], Book.ordered
  end

  test "members cannot move books in the library" do
    sign_in :kevin

    post moves_books_path, params: { id: books(:manual).id, position: 0 }

    assert_response :forbidden
    assert_equal [ books(:handbook), books(:manual) ], Book.ordered
  end
end
