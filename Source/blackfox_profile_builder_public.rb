# SPDX-License-Identifier: GPL-3.0-only
require 'sketchup.rb'
require 'extensions.rb'
module BlackFox
  module ProfileBuilderPublic
    unless file_loaded?(__FILE__)
      extension=SketchupExtension.new('BlackFox Profile Builder','blackfox_profile_builder_public/main')
      extension.description='Native SketchUp profiles, swept members, assemblies and quantities. Free, open-source extension.'
      extension.version='1.0.1'
      extension.creator='David Mavrov'
      extension.copyright='GPL-3.0-only; catalog sources and notices included'
      Sketchup.register_extension(extension,true)
      file_loaded(__FILE__)
    end
  end
end

