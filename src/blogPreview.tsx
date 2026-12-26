import React,{useState} from 'react'
import {createRoot} from 'react-dom/client'
import {I18nextProvider} from 'react-i18next'
import i18n from './i18n'
import './shadcn.css'
import './mobile-responsive.css'
import BlogPage,{type Entry} from './pages/Blog'
const entries:Entry[]=[{update_number:63,published_at:'2026-12-21T23:59:00Z',title:'Race preparation progress',body:'Improved indicators distinguishing saved race plans from locked race plans.',translations:{de:{title:'Fortschritt der Rennvorbereitung',body:'Klare Anzeigen für gespeicherte und gesperrte Rennpläne.'}}},{update_number:0,published_at:'2026-12-10T00:00:00Z',title:'Official launch',body:'ProPeloton Manager officially launched.'}]
function Preview(){
 const [blog,setBlog]=useState(1),[inbox,setInbox]=useState(1),[open,setOpen]=useState(false),[view,setView]=useState('')
 const badge=(n:number)=>n>0?<span className="ml-2 rounded-full bg-red-600 px-2 py-0.5 text-xs text-white">{n}</span>:null
 return <div className="min-h-screen bg-slate-100 p-4"><p className="mb-4 text-sm text-amber-800">Development preview — sample articles and simulated menu; no game login required.</p><div className="flex gap-4"><aside className="w-48 rounded bg-slate-900 p-4 text-white">ProPeloton Manager<div className="mt-8 text-sm">Version 1.3.3</div></aside><main className="flex-1"><header className="mb-4 rounded bg-white p-3"><button onClick={()=>setOpen(!open)}>Menu{badge(blog+inbox)}</button><select className="ml-4" onChange={e=>void i18n.changeLanguage(e.target.value)}><option value="en">English</option><option value="de">Deutsch</option></select>{open&&<div className="mt-3 flex flex-col items-start gap-3"><button onClick={()=>{setInbox(0);setView('Inbox');setOpen(false)}}>Inbox{badge(inbox)}</button><button>Forum</button><button onClick={()=>{setBlog(0);setView('Blog');setOpen(false)}}>Blog{badge(blog)}</button><button>Preferences</button></div>}</header>{view==='Blog'?<BlogPage previewEntries={entries}/>:<p>{view||'Open Menu to test notifications.'}</p>}</main></div></div>
}
createRoot(document.getElementById('root')!).render(<I18nextProvider i18n={i18n}><Preview/></I18nextProvider>)
