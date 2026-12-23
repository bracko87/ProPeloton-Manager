import "../../src/shadcn.css";
import React, {useState} from "react";
import {createRoot} from "react-dom/client";
import TravelOptionSelector, {type RaceTravelOption} from "../../src/pages/dashboard/race-preparation/TravelOptionSelector";

function Preview(){
 const [days,setDays]=useState<1|2|3>(1);
 const [mode,setMode]=useState("editable");
 const [points,setPoints]=useState(8);
 const value:RaceTravelOption={enabled:mode!=="disabled",preparation_id:"preview",travel_days:days,departure_game_at:"2000-02-"+(20-days)+"T12:00:00",composition_lock_game_at:"2000-02-"+(days===1?19:19-days)+"T12:00:00",actual_departure_game_at:null,editable:mode!=="locked",estimated_travel_fatigue:10,potential_extra_recovery_two:points,potential_extra_recovery_three:points*2};
 return <main className="mx-auto max-w-3xl space-y-4 p-6"><h1 className="text-xl font-bold">Travel UI — isolated fixture</h1><p>Simulated responses only. No database or authentication connection.</p><label>Scenario <select value={mode} onChange={e=>setMode(e.target.value)}>{["editable","locked","conflict","disabled"].map(m=><option key={m}>{m}</option>)}</select></label><label className="block">Recovery points per rest day <select value={points} onChange={e=>setPoints(Number(e.target.value))}>{[6,8,10,12].map(p=><option key={p}>{p}</option>)}</select></label><TravelOptionSelector value={value} translate={(_,fallback)=>fallback} onSave={async d=>{await new Promise(r=>setTimeout(r,300));if(mode==="conflict")throw Error("fixture conflict");setDays(d)}}/><section className="rounded border p-4"><h2 className="font-semibold">Illustrative quote fixture</h2><p>Transportation: $7,592</p><p>Accommodation: ${2700*days}</p><p>Total: ${7592+2700*days}</p></section><section className="rounded border p-4"><h2 className="font-semibold">Calendar fixture — February</h2><div className="grid grid-cols-5 gap-2">{[16,17,18,19,20].map(day=><div key={day} className="min-h-24 rounded border p-2 text-sm"><strong>{day}</strong>{mode!=="disabled" && day===(days===1?19:19-days) && <p className="bg-sky-50 text-sky-900">Composition lock</p>}{mode!=="disabled" && day===20-days && <p className="bg-sky-50 text-sky-900">Planned departure</p>}{day===20 && <p className="bg-green-100">Race start</p>}</div>)}</div></section></main>
}
createRoot(document.getElementById("root")!).render(<Preview/>);
