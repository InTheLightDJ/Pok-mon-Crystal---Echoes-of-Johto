#===============================================================================
# Crafting - the Crafting Box screen (320x288), drawn like the Ocarina screen.
#   top:     4 slots = what comes out (shown once you know the recipe)
#   middle:  tabs (Goods = the Crafting Pouch, Items = the Bag) and a grid of
#            what you can put in
#   bottom:  buttons
# Keys: arrows move, Use puts the item in, Back takes the last one out (or
# closes), Action crafts, Special switches Goods/Items. The mouse works too:
# click an item to put it in, a slot to take it out, a tab or a button.
#===============================================================================
module Crafting
  class Screen
    BG       = Color.new(30, 36, 44)
    PANEL    = Color.new(54, 64, 78)
    PANEL_HI = Color.new(82, 96, 116)
    SLOT_BG  = Color.new(40, 46, 56)
    TEXT     = Color.new(248, 248, 248)
    DIM      = Color.new(160, 170, 185)
    FADED    = Color.new(100, 106, 118)
    ACCENT   = Color.new(250, 200, 90)
    SEL      = Color.new(120, 220, 160)
    DARK     = Color.new(18, 20, 26)

    SLOT_Y   = 22
    SLOT_S   = 50
    OUT_X    = 252
    INFO_Y   = 78
    TAB_Y    = 96
    TAB_W    = 76
    GRID_X   = 6
    GRID_Y   = 116
    CELL     = 38
    COLS     = 8
    ROWS     = 3
    NAME_Y   = 232
    BTN_Y    = 256
    BTN_W    = 61
    BTN_H    = 26

    def initialize
      @slots = []
      @tab = :goods
      @cursor = 0
      @top = 0
      @hover = nil
      @icons = {}
      @quit = false
      @redraw = true
      $bag.move_goods_to_pouch
      if list.empty?
        @tab = :items
        @list = nil
      end
    end

    def main
      start
      until @quit
        Graphics.update
        Input.update
        update
        draw if @redraw
      end
    ensure
      dispose
    end

    def start
      @viewport = Viewport.new(0, 0, Graphics.width, Graphics.height)
      @viewport.z = 99_990          # under the message windows
      @sprite = Sprite.new(@viewport)
      @sprite.bitmap = Bitmap.new(Graphics.width, Graphics.height)
      pbSetSystemFont(@sprite.bitmap)
      draw
    end

    def dispose
      @icons.each_value { |b| b.dispose rescue nil }
      @sprite&.bitmap&.dispose
      @sprite&.dispose
      @viewport&.dispose
    end

    #===========================================================================
    # what's in the grid
    #===========================================================================
    def list
      @list ||= if @tab == :goods
                  (GOODS + CRAFTED_GOODS).select { |g| $bag.quantity(g) > 0 }
                else
                  items = []
                  $bag.pockets.each do |pocket|
                    next unless pocket
                    pocket.each { |slot| items << slot[0] if slot && Crafting.can_use?(slot[0]) }
                  end
                  items.uniq
                end
    end

    def refresh_list
      @list = nil
      @cursor = @cursor.clamp(0, [list.length - 1, 0].max)
      scroll_to_cursor
      @redraw = true
    end

    def left(item) = $bag.quantity(item) - @slots.count(item)
    def current = list[@cursor]

    def scroll_to_cursor
      row = @cursor / COLS
      @top = row if row < @top
      @top = row - ROWS + 1 if row >= @top + ROWS
      @top = 0 if @top < 0
    end

    #===========================================================================
    # input
    #===========================================================================
    def update
      update_mouse
      if Input.repeat?(Input::LEFT)       then move(-1)
      elsif Input.repeat?(Input::RIGHT)   then move(1)
      elsif Input.repeat?(Input::UP)      then move(-COLS)
      elsif Input.repeat?(Input::DOWN)    then move(COLS)
      elsif Input.trigger?(Input::USE)    then put_in(current)
      elsif Input.trigger?(Input::BACK)   then @slots.empty? ? (@quit = true) : take_out(@slots.length - 1)
      elsif Input.trigger?(Input::ACTION) then action(:craft)
      elsif Input.trigger?(Input::SPECIAL) then switch_tab(@tab == :goods ? :items : :goods)
      end
    end

    def move(d)
      return if list.empty?
      n = @cursor + d
      return if n < 0 || n >= list.length
      @cursor = n
      scroll_to_cursor
      @redraw = true
    end

    def update_mouse
      pos = (Mouse.getMousePos rescue nil)
      hov = pos ? thing_at(*pos) : nil
      if hov != @hover
        @hover = hov
        @redraw = true
      end
      return unless pos && (Input.trigger?(Input::MOUSELEFT) rescue false)
      case hov&.first
      when :slot   then take_out(hov[1])
      when :cell
        @cursor = hov[1]
        put_in(current)
      when :tab    then switch_tab(hov[1])
      when :button then action(hov[1])
      when :up     then scroll(-1)
      when :down   then scroll(1)
      end
    end

    def scroll(d)
      rows = (list.length + COLS - 1) / COLS
      @top = (@top + d).clamp(0, [rows - ROWS, 0].max)
      @redraw = true
    end

    def thing_at(x, y)
      MAX_SLOTS.times do |i|
        sx = slot_x(i)
        return [:slot, i] if x >= sx && x < sx + SLOT_S && y >= SLOT_Y && y < SLOT_Y + SLOT_S && @slots[i]
      end
      if y >= TAB_Y && y < TAB_Y + 16
        return [:tab, :goods] if x >= GRID_X && x < GRID_X + TAB_W
        return [:tab, :items] if x >= GRID_X + TAB_W + 4 && x < GRID_X + TAB_W * 2 + 4
        return [:up] if x >= 280 && x < 296
        return [:down] if x >= 298 && x < 314
      end
      if y >= GRID_Y && y < GRID_Y + ROWS * CELL && x >= GRID_X && x < GRID_X + COLS * CELL
        i = (@top + (y - GRID_Y) / CELL) * COLS + (x - GRID_X) / CELL
        return [:cell, i] if i < list.length
      end
      if y >= BTN_Y && y < BTN_Y + BTN_H
        c = (x - 2) / (BTN_W + 2)
        return [:button, buttons[c][1]] if c >= 0 && c < buttons.length
      end
      nil
    end

    #===========================================================================
    # doing things
    #===========================================================================
    def put_in(item)
      return unless item
      if @slots.length >= MAX_SLOTS
        pbPlayBuzzerSE
        return
      end
      if left(item) <= 0
        pbPlayBuzzerSE
        return
      end
      pbPlayCursorSE
      @slots << item
      @redraw = true
    end

    def take_out(i)
      return unless @slots[i]
      pbPlayCancelSE
      @slots.delete_at(i)
      @redraw = true
    end

    def switch_tab(t)
      return if t == @tab
      pbPlayCursorSE
      @tab = t
      @cursor = 0
      @top = 0
      refresh_list
    end

    def buttons
      [[_INTL("Craft"), :craft], [_INTL("Empty"), :empty], [_INTL("Recipes"), :book],
       [_INTL("Help"), :help], [_INTL("Close"), :close]]
    end

    def action(a)
      case a
      when :craft
        draw
        Crafting.craft(@slots) { |shown| @sprite.visible = shown }
        refresh_list
      when :empty
        pbPlayCancelSE unless @slots.empty?
        @slots.clear
      when :book
        draw
        Crafting.recipe_book
      when :help
        draw
        help
      when :close then @quit = true
      end
      @redraw = true
    end

    def help
      [_INTL("Put 2 to 4 things in the slots and press Craft to see what comes out!"),
       _INTL("Goods are the crafting goods in your Crafting Pouch (break Pokémon down in the PC boxes to get them). Items are things from your Bag."),
       _INTL("Keys: arrows pick, Use puts it in, Back takes the last one out, Action crafts, Special switches Goods/Items. You can click everything too."),
       _INTL("Once you've found a recipe, the box shows what it will make. Recipes you've found are in the Recipe Book.")].each do |t|
        pbMessage(t)
      end
    end

    #===========================================================================
    # drawing
    #===========================================================================
    def slot_x(i) = 6 + i * (SLOT_S + 6)

    def icon(item)
      @icons[item] = load_icon(item) unless @icons.key?(item)
      @icons[item]&.bitmap
    end

    def load_icon(item)
      if Crafting.mon?(item)
        sp, _lv, form = Crafting.mon_parts(item)
        return AnimatedBitmap.new(GameData::Species.icon_filename(sp, 0, false, false, form))
      end
      AnimatedBitmap.new(GameData::Item.icon_filename(item))
    rescue StandardError
      nil
    end

    def draw_icon(b, item, x, y, size, faded = false)
      bmp = icon(item)
      return unless bmp
      cut = Crafting.mon?(item) ? 64 : 48   # a Pokémon icon: its first 64x64 frame
      src = Rect.new(0, 0, [bmp.width, cut].min, [bmp.height, cut].min)
      b.stretch_blt(Rect.new(x, y, size, size), bmp, src, faded ? 90 : 255)
    end

    def text(b, x, y, w, str, color = TEXT, align = 0, size = 18)
      b.font.size = size
      b.text_offset_y = 4 if b.respond_to?(:text_offset_y=)
      b.font.color = color
      b.draw_text(x, y, w, 14, str.to_s, align)
    end

    def fit(b, str, w)
      b.font.size = 18
      str = str[0...-1] while str.length > 1 && b.text_size(str).width > w
      str
    end

    def box(b, x, y, w, h, fill, border = nil)
      b.fill_rect(x, y, w, h, border || fill)
      b.fill_rect(x + 1, y + 1, w - 2, h - 2, fill) if border
    end

    def draw
      @redraw = false
      b = @sprite.bitmap
      b.clear
      b.fill_rect(0, 0, b.width, b.height, BG)
      draw_title(b)
      draw_slots(b)
      draw_info(b)
      draw_tabs(b)
      draw_grid(b)
      draw_name(b)
      draw_buttons(b)
    end

    def draw_title(b)
      b.fill_rect(0, 0, b.width, 16, PANEL)
      text(b, 4, 1, 200, _INTL("Crafting Box"))
      known = $PokemonGlobal.crafting_known.length
      total = Crafting.recipes.map { |r| r[2] }.uniq.length
      text(b, 120, 1, 196, _INTL("Recipes {1}/{2}", known, total), ACCENT, 2)
    end

    def preview
      return nil if @slots.length < 2
      rec = Crafting.find(@slots)
      return nil unless rec && $PokemonGlobal.crafting_known[rec[2]]
      rec
    end

    def draw_slots(b)
      MAX_SLOTS.times do |i|
        x = slot_x(i)
        hov = @hover == [:slot, i]
        box(b, x, SLOT_Y, SLOT_S, SLOT_S, SLOT_BG, hov ? ACCENT : DIM)
        if @slots[i]
          draw_icon(b, @slots[i], x + 1, SLOT_Y + 1, 48)
        else
          text(b, x, SLOT_Y + 18, SLOT_S, "+", FADED, 1)
        end
      end
      text(b, slot_x(MAX_SLOTS) - 4, SLOT_Y + 18, OUT_X - slot_x(MAX_SLOTS) + 4, "=", ACCENT, 1)
      rec = preview
      box(b, OUT_X, SLOT_Y, SLOT_S + 12, SLOT_S, SLOT_BG, rec ? SEL : FADED)
      if rec && rec[1].is_a?(Symbol) && rec[1] != :MINT
        draw_icon(b, rec[1], OUT_X + 7, SLOT_Y + 1, 48)
      else
        text(b, OUT_X, SLOT_Y + 18, SLOT_S + 12, "?", rec ? SEL : FADED, 1)
      end
    end

    def draw_info(b)
      rec = preview
      msg, col = if @slots.length < 2
                   [_INTL("Put in 2 to 4 things."), DIM]
                 elsif rec
                   [_INTL("Makes: {1}", Crafting.output_text(rec[1])), SEL]
                 else
                   [_INTL("Who knows what this makes... Craft to find out!"), ACCENT]
                 end
      text(b, 4, INFO_Y, b.width - 8, fit(b, msg, b.width - 8), col, 1)
    end

    def draw_tabs(b)
      [[:goods, _INTL("Goods"), GRID_X], [:items, _INTL("Items"), GRID_X + TAB_W + 4]].each do |t, name, x|
        on = @tab == t
        hov = @hover == [:tab, t]
        box(b, x, TAB_Y, TAB_W, 16, on ? PANEL_HI : PANEL, on ? ACCENT : (hov ? TEXT : FADED))
        text(b, x, TAB_Y + 1, TAB_W, name, on ? ACCENT : TEXT, 1)
      end
      rows = (list.length + COLS - 1) / COLS
      text(b, 170, TAB_Y + 1, 104, _INTL("{1} kinds", list.length), DIM, 2)
      text(b, 280, TAB_Y + 1, 16, "^", @top > 0 ? ACCENT : FADED, 1)
      text(b, 298, TAB_Y + 1, 16, "v", @top + ROWS < rows ? ACCENT : FADED, 1)
    end

    def draw_grid(b)
      box(b, GRID_X - 2, GRID_Y - 2, COLS * CELL + 4, ROWS * CELL + 4, DARK)
      if list.empty?
        msg = @tab == :goods ? _INTL("No goods yet. Break Pokémon down in the PC boxes!") : _INTL("Nothing in your Bag can go in.")
        text(b, GRID_X, GRID_Y + 46, COLS * CELL, fit(b, msg, COLS * CELL), DIM, 1)
        return
      end
      (ROWS * COLS).times do |k|
        i = @top * COLS + k
        break if i >= list.length
        item = list[i]
        x = GRID_X + (k % COLS) * CELL
        y = GRID_Y + (k / COLS) * CELL
        border = if i == @cursor then SEL
                 elsif @hover == [:cell, i] then DIM
                 end
        box(b, x + 1, y + 1, CELL - 2, CELL - 2, PANEL, border)
        n = left(item)
        draw_icon(b, item, x + 3, y + 2, 32, n <= 0)
        text(b, x + 2, y + CELL - 16, CELL - 5, n.to_s, n > 0 ? TEXT : FADED, 2, 14)
      end
    end

    def draw_name(b)
      i = @hover&.first == :cell ? @hover[1] : @cursor
      item = list[i]
      return unless item
      name = GameData::Item.get(item).name
      text(b, 6, NAME_Y, 220, fit(b, name, 220), TEXT)
      text(b, 226, NAME_Y, 88, _INTL("have {1}", left(item)), DIM, 2)
    end

    def draw_buttons(b)
      buttons.each_with_index do |btn, c|
        x = 2 + c * (BTN_W + 2)
        hov = @hover == [:button, btn[1]]
        hot = btn[1] == :craft && @slots.length >= 2
        box(b, x, BTN_Y, BTN_W, BTN_H, hov ? PANEL_HI : PANEL, hot ? SEL : (hov ? ACCENT : FADED))
        text(b, x, BTN_Y + 6, BTN_W, btn[0], hot ? SEL : TEXT, 1)
      end
    end
  end
end
