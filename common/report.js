// Спільні засоби генерації звітів (docx-js)
const d=require('docx'),fs=require('fs');
const {Document,Packer,Paragraph,TextRun,Table,TableRow,TableCell,WidthType,ShadingType,BorderStyle,HeadingLevel,LevelFormat,AlignmentType,Footer,PageNumber}=d;
const F="Times New Roman";
let figN=0,tabN=0;
const run=(t,o={})=>new TextRun({text:t,font:F,size:o.size||24,bold:o.b,italics:o.i,color:o.color});
// абзац; підтримує **жирний** у тексті
const P=(t,o={})=>{const parts=String(t).split(/(\*\*[^*]+\*\*)/).filter(x=>x!=='');
  return new Paragraph({alignment:o.al||AlignmentType.JUSTIFIED,spacing:{after:o.after??100,line:312},indent:o.noindent?undefined:{firstLine:o.first??0},keepNext:o.keepNext,
   children:parts.map(x=>x.startsWith('**')?run(x.slice(2,-2),{...o,b:true}):run(x,o))});};
const H1=t=>new Paragraph({heading:HeadingLevel.HEADING_1,children:[new TextRun(t)]});
const H2=t=>new Paragraph({heading:HeadingLevel.HEADING_2,children:[new TextRun(t)]});
const B=(t)=>{const parts=String(t).split(/(\*\*[^*]+\*\*)/).filter(x=>x!=='');return new Paragraph({numbering:{reference:"b",level:0},spacing:{after:60,line:300},alignment:AlignmentType.JUSTIFIED,children:parts.map(x=>x.startsWith('**')?run(x.slice(2,-2),{b:true}):run(x))});};
const N=(t,ref="n1")=>new Paragraph({numbering:{reference:ref,level:0},spacing:{after:60,line:300},alignment:AlignmentType.JUSTIFIED,children:[run(t)]});
const CODE=(text,o={})=>text.replace(/\n$/,'').split('\n').map((l,i,a)=>new Paragraph({spacing:{after:0,line:240},keepLines:true,
  border:{left:{style:BorderStyle.SINGLE,size:12,color:"7F7F7F",space:6}},indent:{left:240},
  shading:{type:ShadingType.CLEAR,fill:"F2F2F2"},
  children:[new TextRun({text:l===''?' ':l,font:"Courier New",size:o.size||18})]})).concat([new Paragraph({spacing:{after:80},children:[]})]);
const bd={style:BorderStyle.SINGLE,size:4,color:"000000"};const borders={top:bd,bottom:bd,left:bd,right:bd};
function cellParas(c,bold){return String(c).split("\n").map(l=>{const parts=l.split(/(\*\*[^*]+\*\*)/).filter(x=>x!=='');
  return new Paragraph({spacing:{after:20},children:(parts.length?parts:['']).map(x=>x.startsWith('**')?run(x.slice(2,-2),{size:21,b:true}):run(x,{size:21,b:bold}))});});}
// tbl(widths, rows, {head:true, caption:'...'}) ; head=false -> перший стовпець виділено
function tbl(w,rows,o={}){const head=o.head!==false;const tot=w.reduce((a,b)=>a+b);const out=[];
  if(o.caption){tabN++;out.push(new Paragraph({alignment:AlignmentType.LEFT,keepNext:true,spacing:{before:120,after:60},children:[run(`Таблиця ${tabN}. ${o.caption}`,{size:22,i:true})]}));}
  out.push(new Table({width:{size:tot,type:WidthType.DXA},columnWidths:w,rows:rows.map((r,i)=>new TableRow({tableHeader:head&&i==0,cantSplit:true,
   children:r.map((c,j)=>new TableCell({borders,width:{size:w[j],type:WidthType.DXA},margins:{top:50,bottom:50,left:100,right:100},
     shading:(head&&i==0)||(!head&&j==0)?{type:ShadingType.CLEAR,fill:"E7E6E6"}:undefined,
     children:cellParas(c,(head&&i==0)||(!head&&j==0))}))}))}));
  out.push(new Paragraph({spacing:{after:100},children:[]}));return out;}
function pngSize(p){const b=fs.readFileSync(p);return [b.readUInt32BE(16),b.readUInt32BE(20)];}
// fig(file, caption, maxWidthPx)
function fig(file,caption,maxW=610,maxH=760){const [w,h]=pngSize(file);const sc=Math.min(1,maxW/w,maxH/h);figN++;
  return [new Paragraph({alignment:AlignmentType.CENTER,keepNext:true,spacing:{before:100,after:40},children:[new d.ImageRun({type:"png",data:fs.readFileSync(file),transformation:{width:Math.round(w*sc),height:Math.round(h*sc)},altText:{title:caption,description:caption,name:file}})]}),
   new Paragraph({alignment:AlignmentType.CENTER,spacing:{after:160},children:[run(`Рис. ${figN}. ${caption}`,{size:22,i:true})]})];}
const blank=()=>new Paragraph({children:[]});
const line=(label)=>new Paragraph({alignment:AlignmentType.RIGHT,spacing:{after:140},children:[run(label+" ")]});
function cover({num,topic,subtitle,variant=true}){const c=[];
  const hd=(t,after=40,b=false)=>new Paragraph({alignment:AlignmentType.CENTER,spacing:{after},children:[run(t,{b,size:26})]});
  c.push(new Paragraph({alignment:AlignmentType.CENTER,spacing:{before:300,after:40},children:[run("МІНІСТЕРСТВО ОСВІТИ І НАУКИ УКРАЇНИ",{size:26})]}));
  c.push(hd("НАЦІОНАЛЬНИЙ ТЕХНІЧНИЙ УНІВЕРСИТЕТ УКРАЇНИ",40,true));
  c.push(hd("«КИЇВСЬКИЙ ПОЛІТЕХНІЧНИЙ ІНСТИТУТ ІМЕНІ ІГОРЯ СІКОРСЬКОГО»",40,true));
  c.push(hd("Факультет інформатики та обчислювальної техніки",40));
  c.push(hd("Кафедра інформаційних систем та технологій",1600));
  c.push(new Paragraph({alignment:AlignmentType.CENTER,spacing:{after:240},children:[run("ЗВІТ",{b:true,size:40})]}));
  c.push(new Paragraph({alignment:AlignmentType.CENTER,spacing:{after:200},children:[run(`з лабораторної роботи №${num}`,{size:30})]}));
  c.push(new Paragraph({alignment:AlignmentType.CENTER,spacing:{after:120},children:[run(`«${topic}»`,{b:true,size:30})]}));
  if(subtitle)c.push(new Paragraph({alignment:AlignmentType.CENTER,spacing:{after:1400},children:[run(subtitle,{size:24,i:true})]}));
  else c.push(new Paragraph({spacing:{after:1400},children:[]}));
  c.push(line("Виконав: студент групи ІК-32 Майборода Михайло Ігорович"));
  if(variant)c.push(line("Варіант: 3"));
  c.push(line("Перевірив: ___________________________"));
  c.push(line("Посилання на репозиторій: https://github.com/undert4k3r-x/network-labs"));
  c.push(new Paragraph({alignment:AlignmentType.CENTER,spacing:{before:1200},children:[run("Київ – 2026",{size:24})]}));
  c.push(new Paragraph({children:[new d.PageBreak()]}));return c;}
function build(out,children){
  const doc=new Document({creator:"",title:"Звіт",styles:{default:{document:{run:{font:F,size:24}}},paragraphStyles:[
   {id:"Heading1",name:"Heading 1",basedOn:"Normal",next:"Normal",quickFormat:true,run:{font:F,size:30,bold:true},paragraph:{spacing:{before:320,after:140},keepNext:true,outlineLevel:0}},
   {id:"Heading2",name:"Heading 2",basedOn:"Normal",next:"Normal",quickFormat:true,run:{font:F,size:26,bold:true},paragraph:{spacing:{before:220,after:100},keepNext:true,outlineLevel:1}}]},
   numbering:{config:[{reference:"b",levels:[{level:0,format:LevelFormat.BULLET,text:"•",alignment:AlignmentType.LEFT,style:{paragraph:{indent:{left:720,hanging:360}}}}]},
    ...["n1","n2","n3","n4","n5","n6","n7","n8"].map(r=>({reference:r,levels:[{level:0,format:LevelFormat.DECIMAL,text:"%1.",alignment:AlignmentType.LEFT,style:{paragraph:{indent:{left:720,hanging:360}}}}]}))]},
   sections:[{properties:{page:{size:{width:11906,height:16838},margin:{top:1134,bottom:1134,left:1701,right:850}}},
    footers:{default:new Footer({children:[new Paragraph({alignment:AlignmentType.CENTER,children:[new TextRun({children:[PageNumber.CURRENT],font:F,size:20})]})]})},
    children:children.flat(Infinity)}]});
  return Packer.toBuffer(doc).then(b=>fs.writeFileSync(out,b));}
module.exports={P,H1,H2,B,N,CODE,tbl,fig,blank,cover,build,run,d,AlignmentType};
