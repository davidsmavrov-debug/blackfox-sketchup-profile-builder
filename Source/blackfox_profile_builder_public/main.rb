# SPDX-License-Identifier: GPL-3.0-only
require 'sketchup.rb'
require 'json'
require 'csv'
Sketchup.require(File.join(__dir__,'catalog'))
Sketchup.require(File.join(__dir__,'native'))
module BlackFox
  module ProfileBuilderPublic
    extend self
    def model; Sketchup.active_model; end
    def send_js(name,value)
      @dialog.execute_script("#{name}(#{JSON.generate(value)})") if @dialog && @dialog.visible?
    end
    def inform(message,kind='ok')
      @last_notice={'text'=>message,'kind'=>kind}
      send_js('notice',@last_notice)
    end
    def guarded
      yield
    rescue StandardError=>e
      inform(e.message,'error')

    end
    def operation(name)
      m=model;m.start_operation("BlackFox: #{name}",true)
      begin
        result=yield
        m.commit_operation
        result
      rescue Exception
        m.abort_operation
        raise
      end
    end
    def revolve_notice(group)
      requested=group.get_attribute(Native::DICT,'revolve_requested_gap_mm',0)
      actual=group.get_attribute(Native::DICT,'revolve_actual_gap_mm',requested)
      actual>requested ? "Profile revolved (automatic axis clearance: #{actual} mm)" : "Profile revolved (axis clearance: #{actual} mm)"
    end
    def current_detail(settings)
      Catalog.detail(Catalog.find(settings.fetch('library'),settings.fetch('profile')))
    end
    def select_groups
      model.selection.grep(Sketchup::Group).select{|g|Native.meta(g)}
    end
    def update_selection(g=nil)
      model.selection.clear if g
      model.selection.add(g) if g
      send_js('selectionInfo',{'count'=>select_groups.size,'edges'=>model.selection.grep(Sketchup::Edge).size})
    end
    def options
      send_js('modelOptions',{'tags'=>model.layers.map(&:name),'materials'=>model.materials.map(&:name),'modelUnits'=>model.options['UnitsOptions']['LengthUnit']})
    end
    def list_libraries
      paths=JSON.parse(Sketchup.read_default('BlackFoxProfileBuilderPublic','customFiles','[]')) rescue []
      paths.each{|p|begin;Catalog.register_custom(p) if File.file?(p);rescue StandardError=>e;nil;end}
      send_js('libraries',Catalog.data.map{|n,rows|{'name'=>n,'count'=>rows.size}})
      options
    end
    def detail_for(lib,name)
      d=Catalog.detail(Catalog.find(lib,name))
      send_js('detail',d.reject{|k,_|k=='rings'})
    end
    def build_path(settings,path,closed=false)
      detail=current_detail(settings)
      g=operation('Build member'){Native.make_member(model.active_entities,detail,settings,path,closed)}
      update_selection(g)
      inform("#{detail['name']} built, #{(Native.length(path,closed)/1000).round(3)} m")
      g
    end
    def draw_path(settings,kind='two_points')
      detail=current_detail(settings)
      on_end=-> { UI.start_timer(0.1,false){show} }
      tool=PickTool.new(kind,on_end) do |points|
        guarded do
          case kind
          when 'stamp'
            g=operation('Stamp profile'){Native.stamp(model.active_entities,detail,settings,points.first)}
            update_selection(g);inform('Section stamped')
          when 'axis'
            g=operation('Revolve profile'){Native.revolve(model.active_entities,detail,settings,*points.first(2),settings.fetch('sweep',360).to_f,settings.fetch('segments',72).to_i)}
            update_selection(g);inform(revolve_notice(g))
          when 'replace'
            replace_member(settings,points,false)
          else
            closed=points.length>2 && Native.norm(Native.vsub(points.first,points.last))<1e-5
            points.pop if closed
            build_path(settings,points,closed)
          end
        end
      end
      @settings=settings
      @dialog.close if @dialog && @dialog.visible?
      model.select_tool(tool)
    end
    def replace_member(settings,path=nil,closed=nil)
      g=select_groups.first || raise(ArgumentError,'Select a BlackFox member')
      old=Native.meta(g)
      path ||= Native.world_path(g,old)
      closed=old['closed'] if closed.nil?
      detail=current_detail(settings)
      built=operation('Edit member') do
        h=Native.make_member(model.active_entities,detail,settings,path,closed)
        g.erase!
        h
      end
      update_selection(built);inform('Member updated')
    end
    def modify_length(kind,amount)
      g=select_groups.first || raise(ArgumentError,'Select a BlackFox member')
      m=Native.meta(g);raise ArgumentError,'Length edits need an open member path' if m['closed']
      path=Native.world_path(g,m); len=Native.length(path,false)
      amount=Float(amount);raise ArgumentError,'Enter a positive distance' unless amount>0
      if kind=='split'
        raise ArgumentError,'Split distance must be inside the member' unless amount<len
        d=current_detail(m['settings'])
        built=operation('Split member') do
          one=Native.make_member(model.active_entities,d,m['settings'],Native.slice_path(path,0,amount),false)
          two=Native.make_member(model.active_entities,d,m['settings'],Native.slice_path(path,amount,len),false)
          g.erase!; [one,two]
        end
        model.selection.clear; model.selection.add(built);update_selection;inform('Member split')
      else
        finish=kind=='shorten' ? len-amount : len+amount
        replace_member(m['settings'],Native.slice_path(path,0,finish),false)
      end
    end
    def quantities
      groups=select_groups
      groups=model.active_entities.grep(Sketchup::Group).select{|g|Native.meta(g)} if groups.empty?
      rows=groups.map do |g|
        m=Native.meta(g); st=m['settings'];len=Native.length(Native.world_path(g,m),m['closed'])/1000.0
        # Volume on the group reflects its transformation. Surface area is measured in world coordinates.
        vol=g.manifold? ? g.volume.to_f*0.0254**3 : nil
        surface=g.entities.grep(Sketchup::Face).sum{|f|f.area(g.transformation).to_f}*0.0254**2
        density=st.fetch('density',7850).to_f
        {'mark'=>st['mark'].to_s,'profile'=>m['name'],'length'=>len,'surface'=>surface,'volume'=>vol,'mass'=>vol && vol*density,'cost'=>len*st.fetch('rate',0).to_f}
      end
      @quantity_rows=rows; send_js('quantityRows',rows)
    end
    def save_csv
      quantities unless @quantity_rows
      path=UI.savepanel('Export quantities',nil,'BlackFox quantities.csv');return unless path
      CSV.open(path,'wb',write_headers:true,headers:['Mark','Profile','Length (m)','Surface (m2)','Volume (m3)','Mass (kg)','Cost']){|csv|@quantity_rows.each{|r|csv<<r.values_at('mark','profile','length','surface','volume','mass','cost')}}
      inform('Quantities exported')
    end
    def add_library
      path=UI.openpanel('Import a BlackFox Profile Builder JSON library',nil,'JSON|*.json||');return unless path
      key=Catalog.register_custom(path)
      paths=JSON.parse(Sketchup.read_default('BlackFoxProfileBuilderPublic','customFiles','[]')) rescue []
      Sketchup.write_default('BlackFoxProfileBuilderPublic','customFiles',JSON.generate((paths+[path]).uniq))
      list_libraries;send_js('chooseLibrary',key);inform('Custom library added')
    end
    def remove_library
      path=UI.openpanel('Choose the registered JSON library to remove',nil,'JSON|*.json||');return unless path
      paths=JSON.parse(Sketchup.read_default('BlackFoxProfileBuilderPublic','customFiles','[]')) rescue []
      Sketchup.write_default('BlackFoxProfileBuilderPublic','customFiles',JSON.generate(paths-[path]))
      Catalog.data.delete("Custom · #{File.basename(path,'.json')}")
      list_libraries;inform('Library unregistered; file kept')
    end
    def capture_library
      f=model.selection.grep(Sketchup::Face).first || raise(ArgumentError,'Select one planar face in the active context')
      vertices=f.outer_loop.vertices.map(&:position); origin=vertices[0]
      normal=f.normal; x=(vertices[1]-origin).normalize; y=normal.cross(x).normalize
      loops=[f.outer_loop]+f.loops.reject{|l|l.outer?}
      rings=loops.map{|loop|['points',loop.vertices.map{|v|d=v.position-origin;[d.dot(x)*0.0254,d.dot(y)*0.0254]}]}
      names=UI.inputbox(['Profile name'],['Custom section'],'Save profile');return unless names
      name=names[0].to_s.strip;raise ArgumentError,'Enter a profile name' if name.empty?
      path=UI.savepanel('Save custom profile library',nil,'Custom sections.json');return unless path
      data=File.file?(path) ? Catalog.load_json(path) : {}
      raise ArgumentError,'A profile with this name already exists' if data.key?(name)
      data[name]=rings;File.write(path,JSON.pretty_generate(data),encoding:'UTF-8')
      key=Catalog.register_custom(path)
      paths=JSON.parse(Sketchup.read_default('BlackFoxProfileBuilderPublic','customFiles','[]')) rescue []
      Sketchup.write_default('BlackFoxProfileBuilderPublic','customFiles',JSON.generate((paths+[path]).uniq))
      list_libraries;send_js('chooseLibrary',key);inform('Profile saved without altering the selected face')
    end
    def assembly(settings,recipe)
      detail=current_detail(settings); path,closed=Native.selected_path(model.selection)
      raise ArgumentError,'Assembly needs an open path' if closed
      n=recipe.fetch('rails',1).to_i; raise ArgumentError,'Rail count must be 1–30' unless n.between?(1,30)
      gap=Float(recipe.fetch('gap',350));elev=Float(recipe.fetch('elevation',0))
      spacing=Float(recipe.fetch('spacing',1000));raise ArgumentError,'Spacing must be positive' unless spacing>0
      length=Native.length(path,false); from=Float(recipe.fetch('start',0));to=length-Float(recipe.fetch('end',0))
      raise ArgumentError,'Setbacks exceed the path' if from<0 || to<from
      copies=((to-from)/spacing).floor;raise ArgumentError,'Too many repeating parts' if copies>2000
      g=operation('Build assembly') do
        parent=model.active_entities.add_group; parent.name="Assembly · #{detail['name']}"
        n.times do |i|
          rs=settings.merge('oy'=>settings.fetch('oy',0).to_f+elev+i*gap)
          Native.make_member(parent.entities,detail,rs,path,false)
        end
        file=recipe.fetch('part','').to_s
        if !file.empty?
          raise ArgumentError,'Choose a valid SketchUp component (.skp)' unless File.file?(file) && File.extname(file).downcase=='.skp'
          definition=model.definitions.load(file)
          step=recipe['even'] && copies>0 ? (to-from)/copies : spacing
          distances=(0..copies).map{|i|from+i*step}.select{|d|d<=to+1e-7}
          distances.delete_if{|d|(d-from).abs<1e-7} unless recipe['at_start']
          distances<<to if recipe['at_end'] && distances.none?{|d|(d-to).abs<1e-7}
          distances.delete_if{|d|(d-to).abs<1e-7} unless recipe['at_end']
          if recipe['corners']
            s=0;path.each_cons(2){|a,b|s+=Native.norm(Native.vsub(b,a));distances<<s if s>from && s<to}
          end
          distances.uniq.sort.each do |d|
            p,t=Native.path_at(path,d)
            if recipe.fetch('upright',true)
              up=[0,0,1]; horiz=[t[0],t[1],0]
              horiz=[1,0,0] if Native.norm(horiz)<1e-7
              xx=Native.unit(horiz); yy=Native.cross(up,xx);zz=up
            else
              x,y,z=Native.frame(t);xx=z;yy=x;zz=y
            end
            p=Native.vadd(p,Native.vadd(Native.mul(yy,recipe.fetch('side',0).to_f),Native.mul(zz,recipe.fetch('up',0).to_f)))
            tr=Geom::Transformation.axes(Native.point3(p),Geom::Vector3d.new(*xx),Geom::Vector3d.new(*yy),Geom::Vector3d.new(*zz))
            tr*=Geom::Transformation.rotation(ORIGIN,Z_AXIS,recipe.fetch('rotation',0).to_f*Math::PI/180)
            tr*=Geom::Transformation.scaling(1,-1,1) if recipe['mirror']
            parent.entities.add_instance(definition,tr)
          end
        end
        parent
      end
      update_selection(g);inform('Assembly created')
    end
    def show
      if @dialog && @dialog.visible?
        @dialog.bring_to_front;return
      end
      @dialog=UI::HtmlDialog.new(dialog_title:'Profile Builder',preferences_key:'BlackFox.ProfileBuilder.Public',scrollable:true,resizable:true,width:1040,height:790,min_width:800,min_height:620,style:UI::HtmlDialog::STYLE_DIALOG)
      @dialog.set_file(File.join(ROOT,'dialog.html'))
      @dialog.add_action_callback('ready'){|_|guarded{list_libraries;update_selection;send_js('restore',@settings||{});send_js('notice',@last_notice) if @last_notice}}
      @dialog.add_action_callback('library'){|_,lib|guarded{send_js('profiles',{'library'=>lib,'names'=>Catalog.entries(lib).map{|e|e['name']}})}}
      @dialog.add_action_callback('profile'){|_,lib,name|guarded{detail_for(lib,name)}}
      @dialog.add_action_callback('remember'){|_,json|@settings=JSON.parse(json) rescue {}}
      @dialog.add_action_callback('command') do |_,cmd,json|
        guarded do
          arg=JSON.parse(json);s=arg['settings']||{};@settings=s unless s.empty?
          case cmd
          when 'straight'
            len=Float(s.fetch('length',1000));raise ArgumentError,'Length must be positive' unless len>0
            build_path(s,[[0,0,0],[len,0,0]])
          when 'selection'
            path,closed=Native.selected_path(model.selection);build_path(s,path,closed)
          when 'draw';draw_path(s)
          when 'stamp'
            d=current_detail(s);g=operation('Stamp profile'){Native.stamp(model.active_entities,d,s,[0,0,0])};update_selection(g);inform('Section stamped')
          when 'pick_stamp';draw_path(s,'stamp')
          when 'revolve'
            path,closed=Native.selected_path(model.selection);raise ArgumentError,'Select exactly one axis edge' unless path.size==2 && !closed
            g=operation('Revolve'){Native.revolve(model.active_entities,current_detail(s),s,*path,s.fetch('sweep',360).to_f,s.fetch('segments',72).to_i)};update_selection(g);inform(revolve_notice(g))
          when 'pick_axis';draw_path(s,'axis')
          when 'read'
            g=select_groups.first || raise(ArgumentError,'Select a BlackFox member');send_js('restore',Native.meta(g)['settings'])
          when 'apply';replace_member(s)
          when 'replace_path'
            g=select_groups.first || raise(ArgumentError,'Select a BlackFox member first')
            draw_path(Native.meta(g)['settings'],'replace')
          when 'extend','shorten','split';modify_length(cmd,arg.fetch('amount',100))
          when 'soften','harden'
            gs=model.selection.grep(Sketchup::Group);raise ArgumentError,'Select one or more member groups' if gs.empty?
            operation(cmd.capitalize){gs.each{|g|Native.soft_edges(g,cmd=='soften')}}
            inform(cmd=='soften' ? 'Curved seams softened' : 'Edges hardened')
          when 'quantities';quantities
          when 'csv';save_csv
          when 'refresh';options;update_selection
          when 'import_library';add_library
          when 'remove_library';remove_library
          when 'capture';capture_library
          when 'browse_part'
            part=UI.openpanel('Select repeating SKP component',nil,'SketchUp models|*.skp||');send_js('partPath',part) if part
          when 'assembly';assembly(s,arg['recipe'])
          when 'save_recipe'
            path=UI.savepanel('Save assembly recipe',nil,'Assembly.json');File.write(path,JSON.pretty_generate(arg),encoding:'UTF-8') if path
          when 'load_recipe'
            path=UI.openpanel('Open assembly recipe',nil,'JSON|*.json||');send_js('loadRecipe',Catalog.load_json(path)) if path
          end
        end
      end
      @dialog.center;@dialog.show
    end
    # Native two-point picker. InputPoint is referenced to the previous point for
    # SketchUp's inference engine; both mouse and Measurements input use the same path.
    class PickTool
      def initialize(kind,on_end=nil,&block)
        @kind=kind; @callback=block; @on_end=on_end; @points=[]
        @ip=Sketchup::InputPoint.new; @reference=nil; @candidate=nil
        @done=false; @model=Sketchup.active_model
        @axes=@model.axes.transformation
        @edit_inverse=@model.edit_transform.inverse
        @axis_lock=nil
      end
      def enableVCB?; true; end
      def activate
        set_prompt
      end
      def set_prompt
        text=if @kind=='stamp'
          'BlackFox: pick a point or enter [X,Y,Z]'
        elsif @points.empty?
          'BlackFox: pick start or enter [X,Y,Z]'
        elsif @kind=='replace'
          'BlackFox: pick next point or enter coordinates; Enter finishes path; Esc cancels'
        else
          'BlackFox: pick end, enter [X,Y,Z], <dX,dY,dZ>, or exact length'
        end
        Sketchup.set_status_text(text,SB_PROMPT)
        Sketchup.set_status_text(@points.empty? ? 'Coordinates' : 'Length / coordinates',SB_VCB_LABEL)
      end
      def pick(view,x,y)
        if @reference
          @ip.pick(view,x,y,@reference)
        else
          @ip.pick(view,x,y)
        end
        @candidate=@ip.valid? ? @ip.position : nil
        if @candidate && @axis_lock && @points.last
          v=@candidate-@points.last
          @candidate=@points.last.offset(@axis_lock,v.dot(@axis_lock))
        end
        view.tooltip=@ip.tooltip if @ip.valid?
      end
      def onMouseMove(flags,x,y,view)
        return if @done
        pick(view,x,y)
        if @candidate && @points.last
          Sketchup.set_status_text(@candidate.distance(@points.last).to_l.to_s,SB_VCB_VALUE)
        end
        view.invalidate
      end
      def onLButtonDown(flags,x,y,view); end
      def onLButtonUp(flags,x,y,view)
        return if @done
        pick(view,x,y)
        accept(@candidate,view,@ip) if @candidate
      end
      def accept(point,view,reference=nil)
        return if @done || !point
        if @points.last && point.distance(@points.last)<0.00001
          Sketchup.set_status_text('BlackFox: choose a different endpoint',SB_PROMPT)
          return
        end
        @points << Geom::Point3d.new(point)
        @reference=Sketchup::InputPoint.new(point)
        # Preserve native vertex/edge inference when the accepted point was snapped.
        @reference.copy!(reference) if reference && reference.valid? && reference.position.distance(point)<1e-7
        @axis_lock=nil
        view.lock_inference if view.inference_locked?
        limit=@kind=='stamp' ? 1 : (@kind=='replace' ? nil : 2)
        if limit && @points.size>=limit
          finish(view)
        else
          Sketchup.set_status_text('',SB_VCB_VALUE)
          set_prompt
          view.invalidate
        end
      end
      def parse_coordinates(text)
        str=text.strip
        relative=str.start_with?('<') && str.end_with?('>')
        absolute=str.start_with?('[') && str.end_with?(']')
        return nil unless relative || absolute
        values=str[1...-1].split(str.include?(';') ? ';' : ',').map(&:strip)
        raise ArgumentError,'Enter exactly three coordinates [X,Y,Z] or <dX,dY,dZ>' unless values.size==3 && values.none?(&:empty?)
        coordinates=values.map{|v| n=Sketchup.parse_length(v); raise ArgumentError,"Invalid coordinate: #{v}" unless n && n.finite?; n}
        if relative
          raise ArgumentError,'Set the start point first' unless @points.last
          @points.last+Geom::Vector3d.new(*coordinates).transform(@axes)
        else
          Geom::Point3d.new(*coordinates).transform(@axes)
        end
      end
      def onUserText(text,view)
        return if @done
        p=parse_coordinates(text)
        unless p
          raise ArgumentError,'Enter a start coordinate as [X,Y,Z], or click in the model' if @points.empty?
          length=Sketchup.parse_length(text)
          raise ArgumentError,'Enter a positive length or [X,Y,Z] / <dX,dY,dZ>' unless length && length.finite? && length>0
          direction=@axis_lock || (@candidate && @candidate-@points.last)
          raise ArgumentError,'Point the mouse toward the desired endpoint first' unless direction && direction.length>1e-10
          p=@points.last.offset(direction.normalize,length)
        end
        accept(p,view)
      rescue StandardError=>e
        UI.beep
        Sketchup.set_status_text("BlackFox: #{e.message}",SB_PROMPT)
      end
      def onLButtonDoubleClick(flags,x,y,view)
        # The two-point tool intentionally ignores double clicks; a member is
        # committed exactly once on the second point. Replacement paths can finish.
        finish(view) if !@done && @kind=='replace' && @points.size>1
      end
      def onKeyDown(key,repeat,flags,view)
        return false if @done
        if @points.last
          case key
          when 39 # Right arrow: red axis.
            @axis_lock=Geom::Vector3d.new(1,0,0).transform(@axes).normalize
          when 37 # Left arrow: green axis.
            @axis_lock=Geom::Vector3d.new(0,1,0).transform(@axes).normalize
          when 38 # Up arrow: blue axis.
            @axis_lock=Geom::Vector3d.new(0,0,1).transform(@axes).normalize
          when 40 # Down arrow: clear axis lock.
            @axis_lock=nil
          when 16 # Shift: lock the current native inference.
            if view.inference_locked?
              view.lock_inference
            elsif @reference && @ip.valid?
              view.lock_inference(@reference,@ip)
            end
          when 13
            if @kind=='replace' && @points.size>1
              finish(view);return true
            end
            return false # Measurements text must reach onUserText.
          else
            return false
          end
          view.invalidate;return true
        end
        false
      end
      def onKeyUp(key,repeat,flags,view)
        if key==16 && view.inference_locked?
          view.lock_inference
          view.invalidate
        end
        false
      end
      def onCancel(reason,view)
        return if @done
        @done=true
        view.lock_inference if view.inference_locked?
        @model.select_tool(nil)
        @on_end.call if @on_end
      end
      def deactivate(view)
        view.invalidate
        return if @done
        @done=true
        @on_end.call if @on_end
      end
      def resume(view); set_prompt;view.invalidate;end
      def getExtents
        box=Geom::BoundingBox.new
        box.add(@model.bounds) unless @model.bounds.empty?
        @points.each{|p|box.add(p)}
        box.add(@candidate) if @candidate
        box
      end
      def finish(view)
        return if @done
        @done=true
        view.lock_inference if view.inference_locked?
        points=@points.map{|p|Native.point_mm(p.transform(@edit_inverse))}
        @model.select_tool(nil)
        begin
          @callback.call(points)
        ensure
          @on_end.call if @on_end
        end
      end
      def draw(view)
        @ip.draw(view) if @ip.valid? && @ip.display?
        if @points.size>1
          view.drawing_color='deepskyblue';view.line_width=2;view.draw(GL_LINE_STRIP,@points)
        end
        if @points.last && @candidate && @points.last.distance(@candidate)>1e-8
          view.line_width=2;view.set_color_from_line(@points.last,@candidate);view.draw(GL_LINES,[@points.last,@candidate])
        end
        view.draw_points(@points,7,2,'deepskyblue') unless @points.empty?
      end
    end

    unless file_loaded?(__FILE__)
      cmd=UI::Command.new('Profile Builder'){show}
      cmd.tooltip='BlackFox Profile Builder';cmd.status_bar_text='Profile modeling and quantities'
      icon=File.join(ROOT,'icon.png')
      if File.exist?(icon);cmd.small_icon=icon;cmd.large_icon=icon;end
      UI.menu('Extensions').add_item(cmd)
      toolbar=UI::Toolbar.new('BlackFox Profile Builder');toolbar.add_item(cmd);toolbar.restore
      file_loaded(__FILE__)
    end
  end
end

