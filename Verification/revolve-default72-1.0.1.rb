require 'json'
root=File.expand_path('../Source',__dir__)
log=File.join(__dir__,"revolve-default72-#{Sketchup.version.split('.').first}.json")
File.write(log,JSON.generate({'status'=>'waiting'}))
UI.start_timer(8,false) do
  begin
    m=Sketchup.active_model
    raise 'A new, blank model is required' unless (m.path.empty? || File.basename(m.path).start_with?('RevolveTest-')) && m.entities.all?{|e|e.is_a?(Sketchup::ComponentInstance)}
    results=[]
    m.start_operation('BlackFox default revolution and member smoke tests',true)
    begin
      [['Public','blackfox_profile_builder_public','ProfileBuilderPublic']].each do |label,folder,mod|
        src=File.join(root,folder)
        load(File.join(src,'catalog.rb'))
        load(File.join(src,'native.rb'))
        load(File.join(src,'main.rb'))
        b=BlackFox.const_get(mod);c=b::Catalog;n=b::Native
        ['CHS','RHS','SHS'].each do |family|
          lib=c.data.keys.find{|k|k.end_with?(family+'-CF')}
          e=c.entries(lib)[c.entries(lib).size/2];d=c.detail(e)
          s={'library'=>lib,'profile'=>e['name'],'radial_gap'=>0,'auto_radial_gap'=>true,'soften'=>true}
          g=nil; specimen={'edition'=>label,'family'=>family,'profile'=>e['name'],'sweep'=>90,'segments'=>72}
          begin
            g=n.revolve(m.active_entities,d,s,[0,0,0],[0,0,1000],90) # default resolution
            raise 'invalid native closed solid' unless g.manifold? && g.entities.grep(Sketchup::Edge).all?{|edge|edge.faces.size==2} && n.revolve_vertex_fans?(g)
            gap=g.get_attribute(n::DICT,'revolve_actual_gap_mm',-1)
            message=b.revolve_notice(g)
            raise 'actual clearance not reported in mm' unless gap>=0 && message.include?(gap.to_s) && message.include?('mm')
            actual=g.entities.grep(Sketchup::Edge).flat_map(&:vertices).uniq.map{|v|p=v.position.transform(g.transformation);Math.hypot(p.x.to_f,p.y.to_f)*25.4}.min
            raise 'geometry and reported clearance mismatch' unless (actual-gap).abs<1e-5
            specimen.merge!('status'=>'PASS','actual_gap'=>actual,'notice'=>message)
          rescue Exception=>ex
            specimen.merge!('status'=>'FAIL','error'=>ex.message,'line'=>ex.backtrace.first)
          ensure
            g.erase! if g && g.valid?
          end
          results<<specimen
          tests={'straight'=>[[0,0,0],[1000,0,0]],'miter'=>[[0,0,0],[1000,0,0],[1000,1000,0]],'3d'=>[[0,0,0],[1000,1000,1000]],'stamp'=>nil}
          tests.each do |name,path|
            g=nil; specimen={'edition'=>label,'family'=>family,'test'=>name}
            begin
              if path
                g=n.make_member(m.active_entities,d,s,path,false)
                raise 'member became non-manifold' unless g.manifold?
              else
                g=n.stamp(m.active_entities,d,s,[0,0,0])
                f=g.entities.grep(Sketchup::Face).first
                raise 'hollow stamp lost its hole' unless f && f.loops.size==2
              end
              specimen['status']='PASS'
            rescue Exception=>ex
              specimen.merge!('status'=>'FAIL','error'=>ex.message,'line'=>ex.backtrace.first)
            ensure
              g.erase! if g && g.valid?
            end
            results<<specimen
          end
          File.write(log,JSON.pretty_generate({'status'=>'running','results'=>results}),encoding:'UTF-8')
        end
      end
    ensure
      m.abort_operation
    end
    File.write(log,JSON.pretty_generate({'status'=>'finished','version'=>Sketchup.version,'ruby'=>RUBY_VERSION,'passed'=>results.count{|r|r['status']=='PASS'},'failures'=>results.select{|r|r['status']!='PASS'},'results'=>results}),encoding:'UTF-8')
  rescue Exception=>ex
    File.write(log,JSON.pretty_generate({'status'=>'error','error'=>ex.message,'trace'=>ex.backtrace}),encoding:'UTF-8')
  end
end
