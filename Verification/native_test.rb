# Run in a new, empty SketchUp model.
root=File.expand_path('../Source',__dir__)
log=File.join(__dir__,'native-2026.log')
File.write(log,'Startup script loaded; awaiting SketchUp document')

UI.start_timer(5,false) do
  begin
    Sketchup.require(File.join(root,'blackfox_profile_builder_public','main')) unless defined?(BlackFox::ProfileBuilderPublic::Native)
    b=BlackFox::ProfileBuilderPublic; c=b::Catalog; n=b::Native
    model=Sketchup.active_model
    results=[];failures=[];total=0
    raise 'Test needs an empty model; no edits performed' unless model.entities.count.zero? || model.entities.all?{|e|e.is_a?(Sketchup::ComponentInstance)}
    model.start_operation('BlackFox verification',true)
    begin
      c.data.each do |library,rows|
        sample=library.start_with?('Membranes') ? rows : [rows.first,rows[rows.size/2],rows.last].uniq
        sample.each do |e|
          total+=1
          begin
            d=c.detail(e);s={'library'=>library,'profile'=>e['name'],'sx'=>1,'sy'=>1,'soften'=>true}
            g=n.make_member(model.active_entities,d,s,[[0,0,0],[1000,0,0]],false)
            raise 'not manifold' if !d['open'] && !g.manifold?
            if !d['open']
              expected=(c.area(d['points'][0]).abs-d['points'].drop(1).sum{|r|c.area(r).abs})*1000
              actual=g.volume*25.4**3
              raise "volume mismatch #{actual} vs #{expected}" unless (actual-expected).abs <= [expected.abs*0.005,1.0].max
            end
            g.erase!
            results << [library,e['name'],'PASS']
          rescue Exception=>ex
            failures<<[library,e['name'],ex.class.to_s,ex.message,ex.backtrace.first]
          end
        end
      end
      lib='Europe · CHS-CF'; e=c.entries(lib).first; d=c.detail(e); s={'library'=>lib,'profile'=>e['name'],'soften'=>true}
      [[[[0,0,0],[1000,0,0],[1000,1000,0]],false],[[[0,0,0],[1000,0,0],[1000,1000,0],[0,1000,0]],true],[[[0,0,0],[1000,1000,1000]],false]].each do |path,closed|
        begin
          g=n.make_member(model.active_entities,d,s,path,closed)
          raise 'path specimen not manifold' unless g.manifold?
          soft=g.entities.grep(Sketchup::Edge).count(&:soft?)
          raise 'no soft edges' if soft==0
          n.soft_edges(g,false)
          raise 'hardening failed' if g.entities.grep(Sketchup::Edge).any?(&:soft?)
          g.erase!;results << ['path',path.inspect,'PASS']
        rescue Exception=>ex;failures<<['path',path.inspect,ex.message,ex.backtrace.first];end
      end
      begin
        g=n.stamp(model.active_entities,d,s,[0,0,0]);f=g.entities.grep(Sketchup::Face).first
        raise 'stamp not face with hole' unless f && f.loops.size==2
        g.erase!;results << ['hollow stamp','PASS']
      rescue Exception=>ex;failures<<['hollow stamp',ex.message,ex.backtrace.first];end
      begin
        g=n.revolve(model.active_entities,d,s.merge('radial_gap'=>25),[0,0,0],[0,0,1000],360,72)
        raise 'revolve not manifold' unless g.manifold?
        g.erase!;results << ['revolve','PASS']
      rescue Exception=>ex;failures<<['revolve',ex.message,ex.backtrace.first];end
    ensure
      model.abort_operation
    end
    File.write(log,JSON.pretty_generate({'version'=>Sketchup.version,'catalog'=>c.data.values.sum(&:size),'libraries'=>c.data.size,'straight_samples'=>total,'passed'=>results.size,'failures'=>failures,'results'=>results}),encoding:'UTF-8')
    puts 'BlackFox verification finished: ' + results.size.to_s + ' passed; ' + failures.size.to_s + ' failed.'
  rescue Exception=>e
    File.write(log,"#{e.class}: #{e.message}\n#{e.backtrace.join("\n")}",encoding:'UTF-8')
  end
end

