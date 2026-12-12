#===============================================================================
# Blood and Shadow species without an icon of their own (BLOODGENGAR,
# SHADOWLUGIA...) use the regular species' icon (GENGAR, LUGIA) instead of the
# "?" one. Give one its own Graphics/Pokemon/Icons/<SPECIES>.png and that's used.
#===============================================================================
module BaseIcons
  PREFIXES = %w[BLOOD SHADOW]

  # the regular species behind a Blood / Shadow one (nil: it isn't one)
  def self.base_of(species)
    id = (GameData::Species.try_get(species)&.species || species).to_s
    PREFIXES.each do |pre|
      next unless id.start_with?(pre) && id.length > pre.length
      base = id[pre.length..].to_sym
      return base if GameData::Species.exists?(base)
    end
    nil
  end

  def self.placeholder?(file)
    !file || File.basename(file.to_s, ".*") == "000"
  end
end

module GameData
  class Species
    class << self
      alias _base_icons_icon_filename icon_filename unless method_defined?(:_base_icons_icon_filename)
      def icon_filename(species, gender = 0, shiny = false, back = false, form = 0, shadow = false, egg = false)
        ret = _base_icons_icon_filename(species, gender, shiny, back, form, shadow, egg)
        return ret if egg || !BaseIcons.placeholder?(ret)
        base = BaseIcons.base_of(species)
        return ret unless base
        _base_icons_icon_filename(base, gender, shiny, back, 0, shadow, egg) || ret
      end
    end
  end
end
