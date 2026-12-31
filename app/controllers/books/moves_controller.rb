class Books::MovesController < ApplicationController
  before_action :ensure_can_administer, :require_admin_access

  def create
    Book.reorder_to_position(Array(params[:id]), position: params[:position].to_i)
    head :no_content
  end
end
