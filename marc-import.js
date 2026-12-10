
/* Strict MARC-8 decoder, using vendored pymarc character mappings.
   All decoding stays in the browser; the original ISO 2709 bytes are retained. */
function marc8State(){return {g0:0x42,g1:0x45}}
function decodeMARC8(bytes,state=marc8State()){
 let out=[],marks=[],i=0;
 const fail=(msg)=>{throw Error('MARC-8 kodlama hatası: '+msg+' (bayt '+i+'). Orijinal dosya değiştirilmedi.')};
 while(i<bytes.length){
  let b=bytes[i++];
  if(b===0x1b){
   if(i>=bytes.length)fail('eksik kaçış dizisi');
   let next=bytes[i++],set=next,target='g0';
   if(next===0x24){if(i>=bytes.length)fail('eksik çok baytlı karakter seti');set=bytes[i++];if([0x28,0x2c,0x29,0x2d].includes(set)){target=[0x29,0x2d].includes(set)?'g1':'g0';if(i>=bytes.length)fail('eksik karakter seti');set=bytes[i++]}}
   else if([0x28,0x2c,0x29,0x2d].includes(next)){target=[0x29,0x2d].includes(next)?'g1':'g0';if(i>=bytes.length)fail('eksik karakter seti');set=bytes[i++]}
   else if(next===0x73)set=0x42;
   if(!MARC8_MAP[set])fail('tanımsız karakter seti 0x'+set.toString(16));
   state[target]=set;continue;
  }
  if(b===0x20){out.push(' ',...marks);marks=[];continue}
  let set=b>=0x80?state.g1:state.g0,cp=b;
  if(set===0x31){if(i+1>=bytes.length)fail('eksik EACC karakteri');cp=b*65536+bytes[i++]*256+bytes[i++];if(b>=0x80)cp=cp&0x7f7f7f}
  let mapped=MARC8_MAP[set]?.[cp];
  if(mapped===undefined){let odd=MARC8_ODD[cp];if(odd!==undefined)mapped=odd*2;else fail('eşlemesi bulunmayan karakter 0x'+cp.toString(16))}
  let ch=String.fromCodePoint(Math.floor(mapped/2));
  if(mapped%2)marks.push(ch);else{out.push(ch,...marks);marks=[]}
 }
 if(marks.length)fail('temel harfi bulunmayan birleştirici işaret');
 return out.join('').normalize('NFC')
}
function parseISO2709(buf){
 const b=new Uint8Array(buf),ascii=(a,z)=>{let slice=b.subarray(a,z);if(slice.some(x=>x>127))throw Error('ISO 2709 başlık/dizin ASCII olmalı.');return String.fromCharCode(...slice)};
 if(b.length<25)throw Error('ISO 2709 kayıt çok kısa.');
 const leader=ascii(0,24),len=Number(leader.slice(0,5)),base=Number(leader.slice(12,17));
 if(!/^\d{5}$/.test(leader.slice(0,5))||!/^\d{5}$/.test(leader.slice(12,17))||len!==b.length||b[len-1]!==29||base<25||base>=len||b[base-1]!==30||(base-25)%12!==0)throw Error('Geçersiz veya çoklu ISO 2709 kaydı. Tek kayıt yükleyin.');
 if(leader[9]!=='a'&&leader[9]!==' ')throw Error('LDR/09 karakter kodlaması tanınmadı: '+leader[9]);
 const utf8=leader[9]==='a',decoder=utf8?new TextDecoder('utf-8',{fatal:true}):null;
 const out=[fld('LDR',' ',' ',[],leader)];
 for(let p=24;p<base-1;p+=12){
  let tag=ascii(p,p+3),length=ascii(p+3,p+7),offset=ascii(p+7,p+12);
  if(!/^\d{3}$/.test(tag)||!/^\d{4}$/.test(length)||!/^\d{5}$/.test(offset))throw Error('ISO 2709 dizin hatası.');
  let n=Number(length),start=base+Number(offset),end=start+n;
  if(n<1||start<base||end>len-1||b[end-1]!==30)throw Error(tag+' alanının ISO 2709 dizini geçersiz.');
  let state=marc8State(),decode=bytes=>{try{return utf8?decoder.decode(bytes):decodeMARC8(bytes,state)}catch(e){throw Error(tag+' · '+e.message)}};
  if(isControl(tag)){out.push(fld(tag,' ',' ',[],decode(b.subarray(start,end-1))));continue}
  if(n<5)throw Error(tag+' veri alanı eksik.');
  let ind=ascii(start,start+2);if(!/^[ a-z0-9]{2}$/i.test(ind))throw Error(tag+' göstergeleri geçersiz.');
  let subs=[],pos=start+2;
  while(pos<end-1){if(b[pos++]!==31||pos>=end-1)throw Error(tag+' alt alan ayırıcı hatası.');let code=ascii(pos,pos+1);pos++;let next=pos;while(next<end-1&&b[next]!==31)next++;subs.push({code,value:decode(b.subarray(pos,next))});pos=next}
  out.push(fld(tag,ind[0],ind[1],subs));
 }
 return out
}
