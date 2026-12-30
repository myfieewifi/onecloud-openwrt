
(function(window,document){'use strict';if(window.luciOUI)
return;var base=document.currentScript.src.replace(/[^/]*$/,'');var database,pending,devices=Object.create(null);var keywords=[[/(华为|huawei|harmonyos)/i,'huawei'],[/(荣耀|honor|magic[0-9])/i,'honor'],[/(红米|redmi|小米|xiaomi|poco)/i,'xiaomi'],[/(vivo|维沃)/i,'vivo'],[/(oppo)/i,'oppo'],[/(一加|oneplus)/i,'oneplus'],[/(苹果|iphone|ipad|macbook|apple)/i,'apple'],[/(三星|samsung|galaxy)/i,'samsung'],[/(华硕|asus)/i,'asus'],[/(联想|lenovo|thinkpad)/i,'lenovo'],[/(惠普|\bhp\b)/i,'hp'],[/(戴尔|\bdell\b)/i,'dell'],[/(微软|microsoft|surface)/i,'microsoft'],[/(tplink|tp-?link|普联)/i,'tplink'],[/(网件|netgear)/i,'netgear'],[/(群晖|synology)/i,'synology'],[/(飞牛|fnos)/i,'fnos'],[/(麻雀云|niulink|sparrow)/i,'cloud'],[/(玩客云|迅雷|xunlei|thunder|onecloud)/i,'xunlei'],[/(电视|机顶盒|盒子|投影)/i,'tv'],[/(热水器|热水)/i,'heater'],[/(冰箱|冰柜|冷柜)/i,'fridge'],[/(风扇|\bfan\b)/i,'fan'],[/(插座|插排|插线板|排插)/i,'plug'],[/(摄像头|监控|camera)/i,'camera'],[/(音箱|音响|speaker|小爱|天猫精灵|小度)/i,'speaker'],[/(空调)/i,'aircon'],[/(灯|\blight\b|\blamp\b)/i,'light'],[/(扫地|吸尘)/i,'vacuum'],[/(斐讯|phicomm|k2p)/i,'phicomm'],[/(路由器|router)/i,'router']];function matchName(name){if(typeof name!=='string'||name.length>64)
return null;for(var k=0;k<keywords.length;k++)if(keywords[k][0].test(name))
return keywords[k][1];return null;}function normalize(mac,allowLocal){if(typeof mac!=='string'||!/^(?:[\da-f]{12}|(?:[\da-f]{2}:){5}[\da-f]{2}|(?:[\da-f]{2}-){5}[\da-f]{2})$/i.test(mac))
return null;mac=mac.replace(/[:-]/g,'').toUpperCase();var flags=parseInt(mac.slice(0,2),16);return(flags&1)||(!allowLocal&&(flags&2))?null:mac;}
function load(){if(!pending){pending=new Promise(function(resolve){var xhr=new XMLHttpRequest();xhr.open('GET',base+'vendors-d337209f8c00.json',true);xhr.timeout=5000;xhr.onload=function(){try{if(xhr.status===200){var data=JSON.parse(xhr.responseText);if(Array.isArray(data.vendors)&&data.prefixes&&typeof data.prefixes==='object')
database=data;}}catch(e){}
resolve(database);};xhr.onerror=xhr.ontimeout=xhr.onabort=function(){resolve(null);};xhr.send();});}
return pending;}
function lookup(mac){mac=normalize(mac,true);if(!mac||!database)
return null;if(devices[mac]){for(var v=0;v<database.vendors.length;v++)
if(database.vendors[v][0]===devices[mac])
return database.vendors[v];}
for(var i=0,lengths=[9,7,6];i<lengths.length;i++){var prefix=mac.slice(0,lengths[i]);if(Object.prototype.hasOwnProperty.call(database.prefixes,prefix)){var index=database.prefixes[prefix];return index==null?null:database.vendors[index];}}
return null;}
function decorate(node,mac,fnos,name){if(node.querySelector('.luci-oui-icon'))
return;var icon=document.createElement('img');icon.className='luci-oui-icon';icon.width=icon.height=20;icon.alt='';icon.style.cssText='display:inline-block;width:20px;height:20px;object-fit:contain;vertical-align:middle;margin-inline-end:6px;background:#fff;border-radius:3px;padding:2px;box-sizing:content-box';function setSrc(name){icon.onerror=function(){icon.onerror=function(){icon.remove();};icon.src=base+name+'.svg?c=7';};icon.src=base+'devmgr/'+name+'.svg?c=8';}
function fallback(){icon.title='Unknown vendor';setSrc('computer');}
fallback();node.insertBefore(icon,node.firstChild);var kw=matchName(name);if(kw){icon.title=kw+' (by name)';setSrc(kw);return;}var unicast=normalize(mac,true);var override=unicast&&devices[unicast];if(fnos===true){icon.title='fnOS / FygoOS';setSrc('fnos');return;}
if(unicast&&(parseInt(unicast.slice(0,2),16)&2)&&!override){icon.title='Private MAC';setSrc('phone');return;}
if(!normalize(mac)&&!override)
return;function apply(){var vendor=lookup(mac);if(!vendor||!/^[a-z0-9]+$/.test(vendor[0]))
return;icon.title=vendor[1];setSrc(vendor[0]);}
if(database)
apply();else
load().then(apply);}
window.luciOUI={decorate:decorate,setDevices:function(sections){devices=Object.create(null);(sections||[]).forEach(function(section){var mac=normalize(section.mac,true);if(mac&&typeof section.vendor==='string'&&/^[a-z0-9]+$/.test(section.vendor))
devices[mac]=section.vendor;});}};})(window,document);