# SPDX-License-Identifier: GPL-3.0-only
require 'json'
module BlackFox
  module ProfileBuilderPublic
    ROOT = File.dirname(__FILE__) unless const_defined?(:ROOT)
    VERSION = '1.0.0' unless const_defined?(:VERSION)
    module Catalog
      extend self
      def load_json(path)
        JSON.parse(File.read(path, encoding: 'UTF-8'))
      end
      def natural(name)
        name.downcase.split(/(\d+(?:\.\d+)?|\.\d+)/).map{|part| part.match?(/\A(?:\d+(?:\.\d+)?|\.\d+)\z/) ? [1, part.to_f] : [0,part]}
      end
      def expand(spec)
        kind,*d=spec
        case kind
        when 'points','open'
          d[0].map{|x,y| [x*1000.0,y*1000.0]}
        when 'arcs'
          d[0].flat_map do |part|
            if part.length==2
              [part.map(&:to_f)]
            else
              x,y,r,start,sweep=part
              count=[1,(sweep.abs/7.5).ceil].max
              count.times.map{|i| a=(start+sweep*i.to_f/count)*Math::PI/180; [x+r*Math.cos(a),y+r*Math.sin(a)]}
            end
          end
        when 'rectangle'
          l,b,r,t,cw=d
          pts=[[l,b],[r,b],[r,t],[l,t]].map{|x,y|[x*1000,y*1000]}
          cw ? pts.reverse : pts
        when 'circle'
          x,y,r,n,phase,step=d
          n.times.map{|i| a=phase+i*step; [(x+r*Math.cos(a))*1000,(y+r*Math.sin(a))*1000]}
        when 'rounded_rectangle'
          l,b,r,t,rad,n,cw=d
          pts=[[r-rad,t-rad],[l+rad,t-rad],[l+rad,b+rad],[r-rad,b+rad]].each_with_index.flat_map do |(x,y),q|
            (0..n).map{|i| a=Math::PI/2*(q+i.to_f/n); [(x+rad*Math.cos(a))*1000,(y+rad*Math.sin(a))*1000]}
          end
          cw ? pts.reverse : pts
        else
          raise ArgumentError, "Unsupported contour: #{kind}"
        end
      end
      def clean(ring,open=false)
        a=[]
        ring.each{|p| a << p if a.empty? || Math.hypot(p[0]-a[-1][0],p[1]-a[-1][1])>0.0003}
        a.pop if !open && a.size>1 && Math.hypot(a[0][0]-a[-1][0],a[0][1]-a[-1][1])<0.0003
        raise ArgumentError,'Degenerate contour' if a.size < (open ? 2 : 3)
        a
      end
      def area(r)
        r.each_with_index.sum{|(x,y),i| q=r[(i+1)%r.size]; x*q[1]-y*q[0]}/2.0
      end
      def bounds(rings)
        xs,ys=rings.flatten(1).transpose
        [xs.min,ys.min,xs.max,ys.max]
      end
      def entry(name,spec,standard='',area_mm2=nil)
        {'name'=>name,'rings'=>spec,'standard'=>standard,'area_mm2'=>area_mm2}
      end
      def data
        @data ||= begin
          libs={}
          euro=load_json(File.join(ROOT,'European.json'))
          doc=load_json(File.join(ROOT,'Standardized.json'))

          euro.keys.sort.each{|k| s=euro[k]; libs["Europe · #{k}"]=s['profiles'].sort_by{|n,_|natural(n)}.map{|n,v|entry(n,v['rings'],s['standard'],v['area_mm2'])}}
          doc.keys.sort_by(&:downcase).each{|k|s=doc[k]; libs[k]=s['profiles'].map{|n,v|entry(n,v['rings'],s['standard'],v['area_mm2'])}}
          libs
        end
      end
      def entries(lib)
        data.fetch(lib)
      end
      def find(lib, name)
        entries(lib).find{|e|e['name']==name} || raise(ArgumentError,'Profile not found')
      end
      def detail(e)
        specs=e['rings']; open=specs[0][0]=='open'
        rings=specs.map{|s|clean(expand(s),open)}
        rings=rings.each_with_index.map{|r,i| (area(r)>0)==(i==0) ? r : r.reverse} unless open
        l,b,r,t=bounds(rings)
        e.merge('points'=>rings,'open'=>open,'width'=>r-l,'height'=>t-b,'area_mm2'=>e['area_mm2'] || (open ? 0 : area(rings[0]).abs-rings.drop(1).sum{|p|area(p).abs}))
      end
      def transformed(detail,settings)
        rings=detail['points']; l,b,r,t=bounds(rings)
        anchor=settings['anchor']||'origin'
        ax,ay=anchor=='origin' ? [0,0] : begin
          a=anchor.split(',').map(&:to_f); [l+(r-l)*a[0],b+(t-b)*a[1]]
        end
        sx=Float(settings.fetch('sx',1)); sy=Float(settings.fetch('sy',1))
        raise ArgumentError,'Scale must be finite and positive' unless sx.finite? && sy.finite? && sx>0 && sy>0
        sx=-sx if settings['mirror']
        ang=Float(settings.fetch('rotation',0))*Math::PI/180; c=Math.cos(ang); s=Math.sin(ang)
        ox=Float(settings.fetch('ox',0)); oy=Float(settings.fetch('oy',0))
        rings.map do |ring|
          rr=ring.map{|x,y|x=(x-ax)*sx;y=(y-ay)*sy;[x*c-y*s+ox,x*s+y*c+oy]}
          sx<0 && !detail['open'] ? rr.reverse : rr
        end
      end
      def register_custom(path)
        d=load_json(path); raise ArgumentError,'Expected a BlackFox section library JSON object' unless d.is_a?(Hash)
        key="Custom · #{File.basename(path,'.json')}"
        data[key]=d.map{|name,spec| detail(entry(name,spec)); entry(name,spec)}.sort_by{|e|natural(e['name'])}
        key
      end
    end
  end
end

