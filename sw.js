const CACHE="luki-vision-shell-v3";
self.addEventListener("install",event=>{
 event.waitUntil(caches.open(CACHE).then(cache=>
  cache.addAll(["./","./index.html","./manifest.webmanifest","./icon.svg","./marketplace.html"])
 ));
 self.skipWaiting();
});
self.addEventListener("activate",event=>{
 event.waitUntil((async()=>{
  const keys=await caches.keys();
  await Promise.all(keys.filter(key=>key.startsWith("luki-vision-shell-")&&key!==CACHE).map(key=>caches.delete(key)));
  await self.clients.claim();
 })());
});
self.addEventListener("fetch",event=>{
 if(event.request.method==="GET"){
  event.respondWith(caches.match(event.request).then(response=>response||fetch(event.request)));
 }
});
