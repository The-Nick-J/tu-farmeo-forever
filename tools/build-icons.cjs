// Original pictograms on a 32-unit grid. Run with Node and sharp.
const fs=require('node:fs'), path=require('node:path'), sharp=require('sharp')
const folder=path.join(__dirname,'../Data/Icons')
const shapes={
 settings:'M13 2H19L20 6 23 7 27 5 30 10 27 13V18L30 21 27 26 23 24 20 26 19 30H13L12 26 9 24 5 26 2 21 5 18V13L2 10 5 5 9 7 12 6Z M16 11A5 5 0 1 1 15.99 11',
 map:'M3 8L12 4 21 8 29 4V24L21 28 12 24 3 28Z M12 4V24 M21 8V28',
 target:'M16 2V10 M16 22V30 M2 16H10 M22 16H30 M16 5A11 11 0 1 1 15.99 5 M15 16H17',
 loot:'M3 14V11Q3 6 8 6H24Q29 6 29 11V26H3Z M3 15H12 M20 15H29 M13 13H19V20H13Z',
 vendor:'M3 13L7 5H25L29 13Q26 18 21 13Q16 18 11 13Q6 18 3 13Z M6 17V27H26V17 M13 27V20H19V27',
 auction:'M10 4L24 18 M5 10L19 24 M8 7L22 21 M18 17L28 7 M4 28H20',
 coin:'M16 3A13 13 0 1 1 15.99 3 M16 9L21 16 16 23 11 16Z',
 top:'M4 26V15H12V26 M12 26V6H20V26 M20 26V19H28V26 M2 27H30',
 journal:'M8 4H27V27H8Q4 27 4 23V8Q4 4 8 4Z M5 22H27 M10 5V21 M15 10H22 M15 15H20',
 search:'M14 4A10 10 0 1 1 13.99 4 M21 21L29 29',
 goal:'M6 29V3 M7 5Q13 1 19 5T28 5V18Q23 22 17 18T6 18',
 ore:'M3 12L10 4H22L29 12 16 28Z M3 12H29 M11 12L16 4 21 12 16 28Z',
 clock:'M16 6A12 12 0 1 1 15.99 6 M16 6V2 M12 2H20 M16 11V18L21 20'
}
async function build(){
 fs.mkdirSync(folder,{recursive:true})
 for(const [key,d] of Object.entries(shapes)){
 const svg='<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 32 32"><g stroke-linejoin="round" stroke-linecap="round"><path d="'+d+'" fill="#092431" stroke="#051622" stroke-width="4"/><path d="'+d+'" fill="none" stroke="'+(['target','ore','clock','search'].includes(key)?'#73ecd4':'#ffd684')+'" stroke-width="2.5"/></g></svg>'
 const pixels=await sharp(Buffer.from(svg)).resize(64,64).ensureAlpha().flip().raw().toBuffer()
 for(let i=0;i<pixels.length;i+=4){const red=pixels[i];pixels[i]=pixels[i+2];pixels[i+2]=red}
 fs.writeFileSync(path.join(folder,key+'.tga'),Buffer.concat([Buffer.from([0,0,2,0,0,0,0,0,0,0,0,0,64,0,64,0,32,8]),pixels]))
 }
}
build().catch(e=>{console.error(e);process.exitCode=1})
