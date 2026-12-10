const origin="https://marc-denetim-paneli.vercel.app";
const cors={"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"authorization, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS","Content-Type":"application/json","Cache-Control":"no-store"};
const response=(status:number,obj:unknown)=>new Response(JSON.stringify(obj),{status,headers:cors});
const base=Deno.env.get("SUPABASE_URL")!, secret=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const h={apikey:secret,Authorization:"Bearer "+secret,"Content-Type":"application/json"};
async function api(path:string,opts:RequestInit={}){
 const r=await fetch(base+path,{...opts,headers:{...h,...(opts.headers||{})}});
 if(!r.ok)throw new Error("Kullanıcı işlemi başarısız ("+r.status+")");
 return r.status===204?null:await r.json();
}
async function digest(s:string){return Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(s)))).map(n=>n.toString(16).padStart(2,"0")).join("");}
Deno.serve(async req=>{
 if(req.method==="OPTIONS")return new Response(null,{status:204,headers:cors});
 if(req.method!=="POST"||req.headers.get("Origin")!==origin)return response(403,{error:"Erişim reddedildi"});
 try{
 const b=await req.json();const bootstrap=b.action==="setup";
 if(bootstrap){
  if(typeof b.code!=="string"||await digest(b.code)!=="REPLACE_WITH_SHA256_OF_ONE_TIME_SETUP_CODE")return response(403,{error:"Kurulum kodu geçersiz"});
  const admins=await api("/rest/v1/marc_members?role=eq.admin&select=user_id&limit=1");
  if(admins.length)return response(409,{error:"İlk yönetici zaten oluşturulmuş"});
 }else{
  const token=req.headers.get("Authorization");
  if(!token?.startsWith("Bearer "))return response(401,{error:"Oturum gerekli"});
  const user=await api("/auth/v1/user",{headers:{Authorization:token}});
  const m=await api("/rest/v1/marc_members?user_id=eq."+encodeURIComponent(user.id)+"&select=role,active");
  if(m[0]?.role!=="admin"||m[0]?.active!==true)return response(403,{error:"Yönetici yetkisi gerekli"});
  if(b.action!=="create")return response(400,{error:"Geçersiz işlem"});
 }
 const username=bootstrap?"ismail":String(b.username||"").trim().toLowerCase();
 const name=bootstrap?"İsmail Karaca":String(b.display_name||"").trim();
 const role=bootstrap?"admin":String(b.role||"expert");
 const password=String(b.password||"");
 if(!/^[a-z0-9][a-z0-9._-]{2,39}$/.test(username)||!name||name.length>100||!["admin","expert","uploader","adjudicator","developer"].includes(role)||password.length<10||password.length>72||!/[A-Za-z]/.test(password)||!/[0-9]/.test(password))return response(400,{error:"Kullanıcı adı, ad soyad, rol ve en az 10 karakterli harf/rakam içeren şifre gerekli"});
 const u=await api("/auth/v1/admin/users",{method:"POST",body:JSON.stringify({email:username+"@marc-denetim.example.com",password,email_confirm:true})});
 try{await api("/rest/v1/marc_members",{method:"POST",headers:{Prefer:"return=minimal"},body:JSON.stringify({user_id:u.id,username,display_name:name,role,active:true})});}
 catch(e){try{await api("/auth/v1/admin/users/"+encodeURIComponent(u.id),{method:"DELETE"});}catch{}throw e;}
 return response(200,{username,display_name:name,role});
 }catch(e){return response(400,{error:e instanceof Error?e.message:"İşlem başarısız"});}
});