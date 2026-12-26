# Regression test both independent SketchUp editions. Run at startup in a new, empty model.
require 'json'
root=File.expand_path('../Source',__dir__)
phase='release'
log=File.join(__dir__,"revolve-#{Sketchup.version.split('.').first}-#{phase}.json")
File.write(log,JSON.generate({'status'=>'waiting'}))
UI.start_timer(8,false) do
  begin
    m=Sketchup.active_model
    raise 'A new, blank model is required' unless (m.path.empty? || File.basename(m.path).start_with?('RevolveTest-')) && m.entities.all?{|e|e.is_a?(Sketchup::ComponentInstance)}
    results=[]
    segments=Sketchup.version.to_i<20 ? 12 : 36
    m.start_operation('BlackFox revolve regression test',true)
    begin
      [['Public','blackfox_profile_builder_public','ProfileBuilderPublic']].each do |label,folder,mod|
        src=File.join(root,folder)
        load(File.join(src,'catalog.rb'))
        load(File.join(src,'native.rb'))
        b=BlackFox.const_get(mod)
        c=b::Catalog; n=b::Native
        ['CHS','RHS','SHS'].each do |family|
          lib=c.data.keys.find{|k|k.end_with?(family+'-CF')}
          e=c.entries(lib)[c.entries(lib).size/2]
          d=c.detail(e)
          [90,360].each do |sweep|
            [0,45,-45].each do |rotation|
              [0,25].each do |gap|
                g=nil
                specimen={'edition'=>label,'family'=>family,'profile'=>e['name'],'sweep'=>sweep,'rotation'=>rotation,'requested_gap'=>gap,'segments'=>segments}
                begin
                  s={'library'=>lib,'profile'=>e['name'],'rotation'=>rotation,'radial_gap'=>gap,'soften'=>true}
                  g=n.revolve(m.active_entities,d,s,[0,0,0],[0,0,1000],sweep,segments)
                  raise 'non-manifold edges' unless g.manifold? && g.entities.grep(Sketchup::Edge).all?{|edge|edge.faces.size==2}
                  # At each vertex the incident faces should form a single connected fan.
                  vertices=g.entities.grep(Sketchup::Edge).flat_map(&:vertices).uniq
                  raise 'non-manifold vertex (pinched axis)' if vertices.any? do |vertex|
                    faces=vertex.edges.flat_map(&:faces).uniq
                    seen=[faces.first]; idx=0
                    while idx<seen.size
                      current=seen[idx];idx+=1
                      vertex.edges.each{|edge|edge.faces.each{|f|seen<<f if edge.faces.include?(current) && !seen.include?(f)}}
                    end
                    seen.size!=faces.size
                  end
                  radii=vertices.map{|v|p=v.position.transform(g.transformation);Math.hypot(p.x.to_f,p.y.to_f)*25.4}
                  actual=radii.min
                  raise 'actual gap metadata mismatch' unless (actual-g.get_attribute(n::DICT,'revolve_actual_gap_mm',-1)).abs<1e-5
                  raise "explicit gap changed: #{actual}" if gap>0 && (actual-gap).abs>1e-5
                  # Exact faceted revolution volume by integration of radial first moment.
                  rings=c.transformed(d,s); l=c.bounds(rings)[0]
                  moment=rings.sum do |r|
                    r.each_with_index.sum do |(x,y),i|
                      xx,yy=r[(i+1)%r.size]
                      ((x-l+actual)+(xx-l+actual))*((x-l+actual)*yy-(xx-l+actual)*y)/6.0
                    end
                  end
                  expected=moment*segments*Math.sin(sweep*Math::PI/180/segments)
                  volume=g.volume.to_f*25.4**3
                  raise "volume mismatch #{volume} vs #{expected}" unless volume>0 && (volume-expected).abs <= [expected*0.005,1.0].max
                  specimen.merge!('status'=>'PASS','actual_gap'=>actual,'volume'=>volume)
                rescue Exception=>ex
                  specimen.merge!('status'=>'FAIL','error'=>ex.message,'line'=>ex.backtrace.first)
                ensure
                  g.erase! if g && g.valid?
                end
                results << specimen
                File.write(log,JSON.pretty_generate({'status'=>'running','results'=>results}),encoding:'UTF-8')
              end
            end
          end
        end
        # A plain rectangle with an entire axis edge must preserve true zero clearance.
        d=c.detail(c.entry('Axis-touching rectangle',[['rectangle',0,0,0.1,0.08,false]]))
        [90,360].each do |sweep|
          g=nil
          specimen={'edition'=>label,'family'=>'rectangle','sweep'=>sweep,'requested_gap'=>0,'segments'=>segments,'strict'=>true}
          begin
            g=n.revolve(m.active_entities,d,{'radial_gap'=>0,'auto_radial_gap'=>false},[0,0,0],[0,0,1000],sweep,segments)
            raise 'rectangle zero-gap must remain exact and manifold' unless g.manifold? && g.get_attribute(n::DICT,'revolve_actual_gap_mm',-1)==0
            specimen['status']='PASS'
          rescue Exception=>ex
            specimen.merge!('status'=>'FAIL','error'=>ex.message,'line'=>ex.backtrace.first)
          ensure
            g.erase! if g && g.valid?
          end
          results << specimen
        end
        # A CHS full circle at zero clearance pinches its axis. Strict mode must
        # reject cleanly; explicitly positive dimensions are never increased.
        lib=c.data.keys.find{|k|k.end_with?('CHS-CF')}; d=c.detail(c.entries(lib)[c.entries(lib).size/2])
        [[0,false],[-1,true],[Float::INFINITY,true]].each do |gap,auto|
          before=m.active_entities.size
          specimen={'edition'=>label,'family'=>'CHS strict invalid','requested_gap'=>gap.to_s,'auto'=>auto}
          g=nil
          begin
            begin
              g=n.revolve(m.active_entities,d,{'radial_gap'=>gap,'auto_radial_gap'=>auto},[0,0,0],[0,0,1000],360,segments)
              raise 'invalid case incorrectly accepted'
            rescue ArgumentError=>ex
              raise 'missing actionable error' unless ex.message.downcase.include?('clearance')
              raise 'geometry leaked after rejection' unless m.active_entities.size==before
            end
            specimen['status']='PASS'
          rescue Exception=>ex
            specimen.merge!('status'=>'FAIL','error'=>ex.message,'line'=>ex.backtrace.first)
          ensure
            g.erase! if g && g.valid?
          end
          results << specimen
        end
        File.write(log,JSON.pretty_generate({'status'=>'running','results'=>results}),encoding:'UTF-8')
      end
    ensure
      m.abort_operation
    end
    File.write(log,JSON.pretty_generate({'status'=>'finished','version'=>Sketchup.version,'ruby'=>RUBY_VERSION,'passed'=>results.count{|r|r['status']=='PASS'},'failures'=>results.select{|r|r['status']!='PASS'},'results'=>results}),encoding:'UTF-8')
  rescue Exception=>ex
    File.write(log,JSON.pretty_generate({'status'=>'error','error'=>ex.message,'trace'=>ex.backtrace}),encoding:'UTF-8')
  end
end
