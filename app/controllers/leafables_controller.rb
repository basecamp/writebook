class LeafablesController < ApplicationController
  allow_unauthenticated_access only: :show
  allow_read_only_token_access only: :show

  include SetBookLeaf

  before_action :ensure_editable, except: :show
  before_action :broadcast_being_edited_indicator, only: :update

  def new
    @leafable = new_leafable
  end

  def create
    @leaf = @book.press new_leafable, leaf_params.with_defaults(default_leaf_params)
    position_new_leaf @leaf

    respond_to do |format|
      format.turbo_stream { render }
      format.html { head :no_content }
      format.json { render :show, status: :created }
    end
  end

  def show
    respond_to do |format|
      format.html
      format.md
      format.json
    end
  end

  def edit
  end

  def update
    if stale_write?
      render json: { error: "stale_write", fingerprint: @leaf.fingerprint }, status: :conflict
    else
      @leaf.edit leafable_params: leafable_params, leaf_params: leaf_params

      respond_to do |format|
        format.turbo_stream { render }
        format.html { head :no_content }
        format.json { render :show }
      end
    end
  end

  def destroy
    @leaf.trashed!

    respond_to do |format|
      format.turbo_stream { render }
      format.html { redirect_to book_slug_url(@book) }
      format.json { head :no_content }
    end
  end

  private
    # A sync client sends the fingerprint its copy is based on; refusing a
    # mismatch keeps it from clobbering an edit it hasn't seen. Requests
    # without one (the web editor) keep last-write-wins.
    def stale_write?
      params[:base_fingerprint].present? && params[:base_fingerprint] != @leaf.fingerprint
    end

    def leaf_params
      params.fetch(:leaf, {}).permit(:title)
    end

    def default_leaf_params
      { title: new_leafable.model_name.human }
    end

    def new_leafable
      raise NotImplementedError.new "Implement in subclass"
    end

    def leafable_params
      raise NotImplementedError.new "Implement in subclass"
    end

    def position_new_leaf(leaf)
      if position = params[:position]&.to_i
        leaf.move_to_position position
      end
    end

    def broadcast_being_edited_indicator
      Turbo::StreamsChannel.broadcast_render_later_to @leaf, :being_edited,
        partial: "leaves/being_edited_by", locals: { leaf: @leaf, user: Current.user }
    end
end
