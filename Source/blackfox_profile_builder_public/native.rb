# SPDX-License-Identifier: GPL-3.0-only
module BlackFox
  module ProfileBuilderPublic
    module Native
      extend self
      DICT='BlackFox_ProfileBuilder'.freeze
      FACTOR=100.0
      def vadd(a,b); a.zip(b).map{|x,y|x+y}; end
      def vsub(a,b); a.zip(b).map{|x,y|x-y}; end
      def mul(a,s); a.map{|x|x*s}; end
      def dot(a,b); a.zip(b).sum{|x,y|x*y}; end
      def cross(a,b); [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]; end
      def norm(a); Math.sqrt(dot(a,a)); end
      def unit(a); n=norm(a); raise ArgumentError,'Zero length path segment' if n<1e-8; mul(a,1.0/n); end
      def frame(t)
        t=unit(t); up=t[2].abs>0.999 ? [0,1,0] : [0,0,1]
        x=unit(cross(up,t)); [x,cross(t,x),t]
      end
      def stations(rings,path,closed)
        dirs=(0...(path.length-(closed ? 0 : 1))).map{|i|unit(vsub(path[(i+1)%path.length],path[i]))}
        xr,yr,_=frame(dirs[0])
        base=rings.map{|r|r.map{|x,y|vadd(path[0],vadd(mul(xr,x),mul(yr,y)))}}
        source=base; result=[]
        path.each_with_index do |p,i|
          along=i==0 ? dirs[0] : dirs[i-1]
          normal=if i==0 && !closed
            dirs[0]
          elsif i==path.length-1 && !closed
            dirs[-1]
          else
            unit(vadd(dirs[(i-1)%dirs.length],dirs[i%dirs.length]))
          end
          d=dot(along,normal)
          raise ArgumentError,'Path doubles back' if d.abs<1e-7
          source=source.map{|r|r.map{|q|vadd(q,mul(along,dot(vsub(p,q),normal)/d))}}
          result << source
        end
        dirs.each_with_index do |d,i|
          a=result[i].flatten(1); b=result[(i+1)%result.length].flatten(1)
          raise ArgumentError,'Profile is too wide for this corner' if a.zip(b).any?{|q,w|dot(vsub(w,q),d)<=1e-6}
        end
        [result,dirs]
      end
      def length(path,closed)
        (0...(path.length-(closed ? 0 : 1))).sum{|i|norm(vsub(path[(i+1)%path.length],path[i]))}
      end
      def point_mm(p); [p.x.to_f*25.4,p.y.to_f*25.4,p.z.to_f*25.4]; end
      def point3(mm); Geom::Point3d.new(*mm.map{|x|x/25.4}); end
      def localizer(origin,axes)
        ->(p){q=vsub(p,origin); Geom::Point3d.new(*axes.map{|a|dot(q,a)*FACTOR/25.4})}
      end
      def placement(origin,axes)
        Geom::Transformation.axes(point3(origin),*axes.map{|a|Geom::Vector3d.new(*a)})*Geom::Transformation.scaling(1.0/FACTOR)
      end
      def face!(target,points,holes=[])
        face=if holes.empty?
          target.add_face(points)
        elsif target.respond_to?(:add_face) && !target.is_a?(Sketchup::Entities)
          target.add_face(points,holes:holes)
        else
          f=target.add_face(points)
          raise ArgumentError,'Could not create section cap' unless f && f.valid?
          holes.each do |h|
            inner=target.add_face(h)
            raise ArgumentError,'Could not form hollow section' unless inner && inner.valid? && inner!=f
            inner.erase!
          end
          f
        end
        raise ArgumentError,'SketchUp could not create a face' unless face && face.valid?
        # SketchUp may choose a different winding on XY faces. Match the desired loop normal.
        n=nil
        (1...points.length-1).each do |i|
          v=(points[i]-points[0]).cross(points[i+1]-points[0]); if v.length>1e-9; n=v;break;end
        end
        # The polygon's Newell normal handles concave loops.
        sum=[0.0,0.0,0.0]
        points.each_with_index do |a,i|
          b=points[(i+1)%points.length]
          sum[0]+=(a.y-b.y)*(a.z+b.z);sum[1]+=(a.z-b.z)*(a.x+b.x);sum[2]+=(a.x-b.x)*(a.y+b.y)
        end
        normal=Geom::Vector3d.new(*sum)
        face.reverse! if normal.length>1e-9 && face.normal.dot(normal)<0
        face
      end
      def stitch(entities,stations,closed,open)
        # Native faces, with actual hole loops. EntitiesBuilder avoids split/merge overhead on newer SketchUp.
        draw=lambda do |target|
          unless closed || open
            begin_r=stations.first.map(&:reverse); end_r=stations.last
            face!(target,begin_r.first,begin_r.drop(1))
            face!(target,end_r.first,end_r.drop(1))
          end
          (0...(stations.length-(closed ? 0 : 1))).each do |i|
            stations[i].zip(stations[(i+1)%stations.length]).each do |a,b|
              (0...(a.length-(open ? 1 : 0))).each do |j|
                k=(j+1)%a.size
                poly=[a[j],a[k],b[k],b[j]]
                poly=poly.each_with_object([]){|p,arr|arr<<p unless arr.any?{|q|p.distance(q).to_f<1e-7}}
                next if poly.length<3
                if poly.size==4
                  n=(poly[1]-poly[0]).cross(poly[2]-poly[0])
                  if n.length>1e-10 && ((poly[3]-poly[0]).dot(n)/n.length).abs>1e-6
                    face!(target,[poly[0],poly[1],poly[2]])
                    face!(target,[poly[0],poly[2],poly[3]])
                    next
                  end
                end
                face!(target,poly)
              end
            end
          end
        end
        if entities.respond_to?(:build)
          entities.build{|builder|draw.call(builder)}
        else
          draw.call(entities)
        end
      end
      def soft_edges(group,soft=true,angle=30)
        group.entities.grep(Sketchup::Edge).each do |e|
          next unless e.faces.size==2
          if !soft
            e.soft=false;e.smooth=false;e.hidden=false
          elsif e.faces[0].normal.angle_between(e.faces[1].normal)<=angle*Math::PI/180
            e.soft=true;e.smooth=true
          end
        end
      end
      def decorate(group,detail,settings)
        m=Sketchup.active_model
        name=detail['name']
        group.name=name
        tag=settings['tag']
        group.layer=(tag && !tag.empty? && m.layers[tag]) || m.active_layer
        group.entities.grep(Sketchup::Drawingelement).each{|e|e.layer=m.layers[0] if e.respond_to?(:layer=)}
        mat=settings['material']
        group.material=m.materials[mat] if mat && !mat.empty? && m.materials[mat]
        soft_edges(group, settings.fetch('soften',true))
        group
      end
      def make_member(ents,detail,settings,path,closed=false)
        raise ArgumentError,'Pick at least two distinct path points' if path.size<2 || (closed && path.size<3)
        rings=Catalog.transformed(detail,settings)
        ss,dirs=stations(rings,path,closed)
        axes=frame(dirs[0]); origin=path.first
        g=ents.add_group
        begin
          local=localizer(origin,axes)
          stitch(g.entities,ss.map{|st|st.map{|r|r.map(&local)}},closed,detail['open'])
          if !detail['open'] && !g.manifold?
            raise ArgumentError,'Result is not a closed solid. Check profile and corner clearance.'
          end
          g.transformation=placement(origin,axes)
          decorate(g,detail,settings)
          g.set_attribute(DICT,'metadata',JSON.generate({'library'=>settings['library'],'name'=>detail['name'],'settings'=>settings,'path'=>path.map{|p|axes.map{|a|dot(vsub(p,origin),a)*FACTOR/25.4}},'closed'=>closed,'length_mm'=>length(path,closed),'area_mm2'=>detail['area_mm2']*settings.fetch('sx',1).to_f*settings.fetch('sy',1).to_f}))
          g
        rescue Exception
          g.erase! if g.valid?
          raise
        end
      end
      def stamp(ents,detail,settings,at)
        rings=Catalog.transformed(detail,settings); g=ents.add_group
        begin
          rr=rings.map{|r|r.map{|x,y|Geom::Point3d.new(x*FACTOR/25.4,y*FACTOR/25.4,0)}}
          if detail['open']
            g.entities.add_curve(rr[0])
          elsif g.entities.respond_to?(:build)
            g.entities.build{|b|face!(b,rr.first,rr.drop(1))}
          else
            face!(g.entities,rr.first,rr.drop(1))
          end
          g.transformation=Geom::Transformation.translation(point3(at).to_a)*Geom::Transformation.scaling(1.0/FACTOR)
          decorate(g,detail,settings)
        rescue Exception
          g.erase! if g.valid?;raise
        end
      end
      # Axis clearance is measured from the innermost transformed boundary (mm).
      # Zero may form a valid solid along an axis edge. An isolated axis touch,
      # however, can pinch the vertex fan or create faces too small for SketchUp.
      def revolve_vertex_fans?(group)
        vertices=group.entities.grep(Sketchup::Edge).flat_map(&:vertices).uniq
        vertices.all? do |vertex|
          edges=vertex.edges
          faces=edges.flat_map(&:faces).uniq
          next false if faces.empty?
          neighbors=Hash.new{|h,k|h[k]=[]}
          edges.each do |edge|
            adjacent=edge.faces
            next unless adjacent.size==2
            neighbors[adjacent[0]] << adjacent[1]
            neighbors[adjacent[1]] << adjacent[0]
          end
          seen={faces.first=>true}; queue=[faces.first]
          until queue.empty?
            neighbors[queue.pop].each do |face|
              next if seen[face]
              seen[face]=true
              queue << face
            end
          end
          seen.size==faces.size
        end
      end
      def revolve_geometry(ents,detail,settings,a,side,rings,l,b,start,sweep,segments,gap)
        closed=(sweep-360).abs<1e-7
        g=ents.add_group
        begin
          ss=(segments+(closed ? 0 : 1)).times.map do |i|
            t=sweep*Math::PI/180*i.to_f/segments
            radial=vadd(mul(side,Math.cos(t)),mul(cross(a,side),Math.sin(t)))
            rings.map{|r|r.reverse.map{|x,y|vadd(mul(a,y-b),mul(radial,x-l+gap))}}
          end
          local=localizer([0,0,0],[[1,0,0],[0,1,0],[0,0,1]])
          stitch(g.entities,ss.map{|st|st.map{|r|r.map(&local)}},closed,detail['open'])
          if !detail['open'] && (!g.manifold? || (gap.zero? && !revolve_vertex_fans?(g)))
            raise ArgumentError,'Revolution did not form a closed solid'
          end
          g.transformation=Geom::Transformation.translation(point3(start).to_a)*Geom::Transformation.scaling(1.0/FACTOR)
          decorate(g,detail,settings)
          g
        rescue Exception
          g.erase! if g.valid?;raise
        end
      end
      def revolve(ents,detail,settings,start,finish,sweep=360,segments=72)
        a=unit(vsub(finish,start)); side,_,_=frame(a)
        rings=Catalog.transformed(detail,settings); l,b,r,_=Catalog.bounds(rings)
        raise ArgumentError,'Revolve needs finite profile coordinates' unless rings.flatten(1).all?{|x,y|x.finite? && y.finite?}
        gap=Float(settings.fetch('radial_gap',0))
        raise ArgumentError,'Axis clearance must be finite and nonnegative' unless gap.finite? && gap>=0
        sweep=Float(sweep)
        raise ArgumentError,'Revolution angle must be greater than zero and at most 360 degrees' unless sweep.finite? && sweep>0 && sweep<=360
        segments=[[segments.to_i,8].max,360].min
        # Snap only numerical residue on the intended axis. SketchUp's Length
        # comparison uses geometric tolerance; exact float distance is used in stitch.
        epsilon=[(r-l).abs,1.0].max*1e-10
        rings=rings.map{|ring|ring.map{|x,y|[(x-l).abs<=epsilon ? l : x,y]}}
        requested=gap
        begin
          g=revolve_geometry(ents,detail,settings,a,side,rings,l,b,start,sweep,segments,gap)
        rescue ArgumentError=>error
          # Never modify an explicitly positive dimension. Only a zero that fails
          # may use automatic clearance; users can switch it off for strict zero.
          if gap.zero? && !detail['open']
            unless settings.fetch('auto_radial_gap',true)
              raise ArgumentError,"Zero axis clearance cannot form a closed solid. Enter a positive clearance or enable Auto clearance. (#{error.message})"
            end
            chord=Math.sin(sweep*Math::PI/360/segments)*2
            gap=([(r-l).abs*0.02,0.01/chord].max*1000).ceil/1000.0
            begin
              g=revolve_geometry(ents,detail,settings,a,side,rings,l,b,start,sweep,segments,gap)
            rescue ArgumentError=>retry_error
              raise ArgumentError,"Automatic axis clearance of #{gap} mm was insufficient. Enter a larger positive clearance or reduce segment count. (#{retry_error.message})"
            end
          elsif gap>0
            raise ArgumentError,"Revolution could not be built with the requested #{gap} mm axis clearance. Check profile, clearance or segment count. (#{error.message})"
          else
            raise
          end
        end
        g.set_attribute(DICT,'revolve_requested_gap_mm',requested)
        g.set_attribute(DICT,'revolve_actual_gap_mm',gap)
        g
      end
      def selected_path(selection)
        edges=selection.grep(Sketchup::Edge)
        # A selected native curve contributes all its segments.
        edges=edges.flat_map{|e|e.curve ? e.curve.edges : [e]}.uniq
        raise ArgumentError,'Select one connected chain of edges in the active editing context' if edges.empty?
        graph=Hash.new{|h,k|h[k]=[]}
        edges.each{|e|a,b=e.vertices;graph[a]<<b;graph[b]<<a}
        ends=graph.keys.select{|v|graph[v].size==1}
        raise ArgumentError,'Select an unbranched path' unless graph.values.all?{|a|a.size<=2} && [0,2].include?(ends.size)
        closed=ends.empty?; start=closed ? graph.keys.first : ends.first
        path=[start]; prev=nil; cur=start
        loop do
          nxt=graph[cur].find{|x|x!=prev}
          break if !nxt || nxt==start
          raise ArgumentError,'Path loops unexpectedly' if path.include?(nxt)
          path<<nxt;prev=cur;cur=nxt
        end
        raise ArgumentError,'Selection contains disconnected edges' unless path.size==graph.size
        [path.map{|v|point_mm(v.position)},closed]
      end
      def meta(group)
        raw=group.get_attribute(DICT,'metadata')
        raw && JSON.parse(raw)
      end
      def world_path(group,m)
        m['path'].map{|p|point_mm(Geom::Point3d.new(*p).transform(group.transformation))}
      end
      def path_at(path,distance)
        remaining=distance
        path.each_cons(2) do |a,b|
          seg=vsub(b,a); len=norm(seg)
          return [vadd(a,mul(seg,remaining/len)),unit(seg)] if remaining<=len+1e-7
          remaining-=len
        end
        [path[-1],unit(vsub(path[-1],path[-2]))]
      end
      def slice_path(path,start,finish)
        raise ArgumentError,'Resulting member length must be positive' unless finish>start
        result=[path_at(path,start)[0]];distance=0
        path.each_cons(2) do |a,b|
          distance+=norm(vsub(b,a))
          result<<b if distance>start && distance<finish
        end
        if finish>length(path,false)
          result<<vadd(path[-1],mul(unit(vsub(path[-1],path[-2])),finish-length(path,false)))
        else
          result<<path_at(path,finish)[0]
        end
        result
      end
    end
  end
end

