# Standalone test of the exact catalog and sweep math, not SketchUp's entity kernel.
require_relative '../Source/blackfox_profile_builder_public/catalog'
require_relative '../Source/blackfox_profile_builder_public/native'
require 'json'
c=BlackFox::ProfileBuilderPublic::Catalog;n=BlackFox::ProfileBuilderPublic::Native
failures=[];profiles=0;curved=0;hollows=0;opens=0
c.data.each do |lib,rows|
  rows.each do |e|
    profiles+=1
    begin
      d=c.detail(e);ring=c.transformed(d,{})
      raise 'no envelope' unless d['width']>=0 && d['height']>=0 && (d['width']>0 || d['height']>0)
      raise 'nonfinite point' unless ring.flatten.all?(&:finite?)
      raise 'outer winding' if !d['open'] && c.area(ring.first)<=0
      raise 'hole winding' if !d['open'] && ring.drop(1).any?{|r|c.area(r)>=0}
      opens+=1 if d['open'];hollows+=1 if ring.size>1;curved+=1 if e['rings'].any?{|r|%w[arcs circle rounded_rectangle].include?(r[0])}
      ss,ds=n.stations(ring,[[0,0,0],[1000,0,0]],false)
      raise 'bad station' unless ss.size==2 && (n.length([[0,0,0],[1000,0,0]],false)-1000).abs<1e-8
      raise 'translation' unless ss[0].flatten(1).zip(ss[1].flatten(1)).all?{|a,b|(n.norm(n.vsub(b,a))-1000).abs<1e-6}
    rescue => ex
      failures<<[lib,e['name'],ex.message]
    end
  end
end
detail=c.detail(c.entries('Europe · CHS-CF').first)
ring=c.transformed(detail,{})
tests=[]
[
  [[[0,0,0],[1000,0,0],[1000,1000,0]],false],
  [[[0,0,0],[1000,0,0],[1000,1000,0],[0,1000,0]],true],
  [[[0,0,0],[1000,1000,1000]],false],
  [[[0,0,0],[0,0,1000],[1000,0,1000]],false],
].each do |path,closed|
  begin
    ss,dirs=n.stations(ring,path,closed)
    raise 'wrong station count' unless ss.size==path.size
    dirs.each_with_index{|d,i|ss[i].flatten(1).zip(ss[(i+1)%ss.size].flatten(1)).each{|a,b|raise 'invalid span' if n.dot(n.vsub(b,a),d)<=0}}
    tests<<['path',path,closed,'PASS']
  rescue=>e; failures<<['path',path,e.message];end
end
begin
  r=c.transformed(detail,{'sx'=>2,'sy'=>3,'mirror'=>true,'rotation'=>90,'ox'=>10,'oy'=>20})
  expected=c.area(ring.first)*6
  raise 'scale/rotation/mirror area error' unless (c.area(r.first)-expected).abs<1e-7
  tests<<['scale/rotation/mirror','PASS']
rescue=>e;failures<<['transform',e.message];end
out={'libraries'=>c.data.size,'profiles'=>profiles,'curved'=>curved,'hollow'=>hollows,'open'=>opens,'path_transform_tests'=>tests,'failures'=>failures}
puts JSON.pretty_generate(out)
exit(failures.empty? ? 0 : 1)

