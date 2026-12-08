"""Use the Wireshark dissectors; preserve frame numbers in the original files."""
from pathlib import Path
import subprocess, json, csv, hashlib, os
BASE=Path(__file__).resolve().parents[1]
TS=os.environ.get('TSHARK','tshark')
def run(file, filt, fields):
    cmd=[TS,'-n','-r',str(BASE/'captures'/file),'-Y',filt,'-T','fields','-E','occurrence=f']
    for f in fields: cmd+=['-e',f]
    out=subprocess.run(cmd,check=True,capture_output=True,text=True).stdout
    return [dict(zip(fields,l.split('\t'))) for l in out.splitlines()]
def save(name,file,filt,fields):
    rows=run(file,filt,fields)
    with (BASE/'evidence'/f'{name}.tsv').open('w',encoding='utf-8',newline='') as f:
        w=csv.DictWriter(f,fieldnames=fields,delimiter='\t'); w.writeheader(); w.writerows(rows)
    return rows
tcp=save('tcp-all','tcp-example.pcap','tcp',['frame.number','frame.time_relative','ip.src','ip.dst','tcp.srcport','tcp.dstport','tcp.seq','tcp.seq_raw','tcp.ack','tcp.ack_raw','tcp.len','tcp.flags','tcp.window_size_value','tcp.window_size','tcp.analysis.retransmission','tcp.analysis.fast_retransmission','tcp.analysis.spurious_retransmission','tcp.analysis.zero_window','tcp.analysis.window_full'])
client=[r for r in tcp if r['ip.src']=='192.0.2.5' and int(r['tcp.len'])>0]
server=[r for r in tcp if r['ip.src']=='192.0.2.6']
first6=[]
for r in client[:6]:
    end=int(r['tcp.seq'])+int(r['tcp.len'])
    ack=next(a for a in server if float(a['frame.time_relative'])>float(r['frame.time_relative']) and int(a['tcp.ack'])>=end)
    first6.append(dict(frame=r['frame.number'],seq=r['tcp.seq'],length=r['tcp.len'],sent=r['frame.time_relative'],ack_frame=ack['frame.number'],ack_time=ack['frame.time_relative'],ack=ack['tcp.ack']))
end=max(int(r['tcp.seq'])+int(r['tcp.len']) for r in client)
last_ack=next(r for r in server if int(r['tcp.ack'])>=end)
duration=float(last_ack['frame.time_relative'])-float(client[0]['frame.time_relative'])
stats=dict(first6=first6,total_payload=sum(int(r['tcp.len']) for r in client),unique_payload=end-1,first_send=client[0]['frame.time_relative'],last_ack_frame=last_ack['frame.number'],last_ack=last_ack['frame.time_relative'],duration=duration,throughput=(end-1)/duration,min_receiver_window=min(int(r['tcp.window_size']) for r in server),retransmission_frames=[r['frame.number'] for r in tcp if any(r[k] for k in ['tcp.analysis.retransmission','tcp.analysis.fast_retransmission','tcp.analysis.spurious_retransmission'])],window_full_frames=[r['frame.number'] for r in tcp if r['tcp.analysis.window_full']],zero_window_frames=[r['frame.number'] for r in tcp if r['tcp.analysis.zero_window']])
ip=save('ip-all','ip-example.pcap','ip',['frame.number','frame.time_relative','ip.src','ip.dst','ip.id','ip.ttl','ip.len','ip.hdr_len','ip.proto','ip.flags.df','ip.flags.mf','ip.frag_offset','ip.checksum','icmp.type'])
stats['ip_first_2000']=[r for r in ip if r['ip.id']=='0x32f9' and r['ip.src']=='192.0.2.5']
large=next(r for r in ip if r['ip.src']=='192.0.2.5' and r['ip.frag_offset']=='370')
stats['ip_first_3500']=[r for r in ip if r['ip.id']==large['ip.id'] and r['ip.src']=='192.0.2.5']
stats['first_hop']=[r for r in ip if r['ip.src']=='192.0.2.7'][:5]
for name,file,filt,fields in [
 ('http-basic','http-example.pcap','http',['frame.number','ip.src','ip.dst','http.request.method','http.request.uri','http.request.version','http.accept_language','http.response.version','http.response.code','http.content_length']),
 ('http-conditional','http-conditional-example.pcap','http',['frame.number','http.request.method','http.request.line','http.last_modified','http.response.code','http.content_length']),
 ('arp-example','ethernet-example.pcap','arp',['frame.number','eth.src','eth.dst','eth.type','arp.hw.type','arp.proto.type','arp.hw.size','arp.proto.size','arp.opcode','arp.src.hw_mac','arp.src.proto_ipv4','arp.dst.hw_mac','arp.dst.proto_ipv4']),
 ('dns-example','dns-example.pcap','dns',['frame.number','ip.src','ip.dst','udp.srcport','udp.dstport','udp.length','dns.id','dns.flags.response','dns.qry.name','dns.qry.type','dns.count.queries','dns.count.answers','dns.a']),
 ('udp-example','udp-example.pcap','udp',['frame.number','ip.src','ip.dst','udp.srcport','udp.dstport','udp.length','udp.checksum','dns.qry.name'])]: save(name,file,filt,fields)
(BASE/'evidence'/'analysis.json').write_text(json.dumps(stats,ensure_ascii=False,indent=2),encoding='utf-8')
manifest=[]
for p in sorted((BASE/'captures').glob('*')):
    manifest.append(dict(file=p.name,bytes=p.stat().st_size,sha256=hashlib.sha256(p.read_bytes()).hexdigest()))
(BASE/'evidence'/'sha256.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
print(json.dumps(stats,ensure_ascii=False,indent=2))
