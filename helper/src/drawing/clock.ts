// Only route literal city questions. Let the assistant handle dates, unknown places and travel.
const zones: Record<string, string[]> = {
  "Asia/Kolkata": ["Mumbai","Delhi","New Delhi","Kolkata","Chennai","Hyderabad","Bengaluru","Bangalore","Pune","Ahmedabad","Jaipur","Kochi","Goa","Lucknow","Vellore","India"],
  "Asia/Kathmandu":["Kathmandu","Nepal"], "Asia/Dhaka":["Dhaka"], "Asia/Karachi":["Karachi","Lahore"],
  "Asia/Colombo":["Colombo"],"Asia/Dubai":["Dubai","Abu Dhabi"],"Asia/Singapore":["Singapore"],
  "Asia/Hong_Kong":["Hong Kong"],"Asia/Shanghai":["Beijing","Shanghai"],"Asia/Tokyo":["Tokyo","Japan"],
  "Asia/Bangkok":["Bangkok"],"Asia/Seoul":["Seoul"],"Asia/Manila":["Manila"],"Asia/Jakarta":["Jakarta"],
  "Asia/Kuala_Lumpur":["Kuala Lumpur"], "Asia/Riyadh":["Riyadh"], "Asia/Qatar":["Doha"],
  "Europe/London":["London","Edinburgh"],"Europe/Dublin":["Dublin"],"Europe/Paris":["Paris"],
  "Europe/Berlin":["Berlin","Munich"],"Europe/Rome":["Rome","Milan"],"Europe/Amsterdam":["Amsterdam"],
  "Europe/Madrid":["Madrid","Barcelona"],"Europe/Zurich":["Zurich"],"Europe/Lisbon":["Lisbon"],
  "Europe/Stockholm":["Stockholm"],"Europe/Istanbul":["Istanbul"],"Europe/Moscow":["Moscow"],
  "America/New_York":["New York","New York City","NYC","Boston","Washington DC","Miami"],
  "America/Chicago":["Chicago","Dallas","Austin"],"America/Denver":["Denver"],"America/Phoenix":["Phoenix"],
  "America/Los_Angeles":["Los Angeles","Seattle","San Francisco","San Jose","LA","SF","California"],
  "America/Toronto":["Toronto","Ottawa","Montreal"],"America/Vancouver":["Vancouver"],
  "America/Sao_Paulo":["São Paulo","Sao Paulo"],"America/Mexico_City":["Mexico City"],
  "Australia/Sydney":["Sydney"],"Australia/Melbourne":["Melbourne"],"Australia/Perth":["Perth"],
  "Australia/Brisbane":["Brisbane"],"Pacific/Auckland":["Auckland"],"Pacific/Honolulu":["Honolulu"],
  "Africa/Cairo":["Cairo"],"Africa/Nairobi":["Nairobi"],"Africa/Lagos":["Lagos"],
  "Africa/Johannesburg":["Johannesburg","Cape Town"],"UTC":["UTC","GMT"],
};
const cities = new Map(Object.entries(zones).flatMap(([zone,names])=>names.map(name=>[name.toLowerCase(),{name,zone}] as const)));

export function clockCard(question:string, now=new Date()) {
  if(question.length>190) return;
  const match=/^(?:please )?(?:what(?:’s|'s| is) (?:the )?(?:current |local )?time in|what time is it in|(?:show (?:me )?)?(?:the )?(?:current |local )?time in|compare (?:the )?times? in|world clock for) (.+?)(?: (?:right )?now)?[?!.]*$/i.exec(question.trim().replace(/\s+/g," "));
  if(!match) return;
  const names=match[1]!.toLowerCase().split(/,? (?:and|&) |, */);
  if(names.length>4) return;
  const places: {name:string;zone:string}[]=[];
  for (const place of names) {
    const city=cities.get(place.trim());
    if(!city || places.includes(city)) return;
    places.push(city);
  }
  const speech=places.map(({name,zone})=>{
    const time=new Intl.DateTimeFormat("en-US",{timeZone:zone,hour:"numeric",minute:"2-digit",hour12:true}).format(now);
    return "It’s "+time+" in "+name+".";
  }).join(" ");
  const rows=places.map(({name,zone})=>'{city:'+JSON.stringify(name)+',zone:'+JSON.stringify(zone)+'}');
  return {speech,lines:["root = Stack([clock])","clock = WorldClock(["+rows.join(", ")+"])"]};
}
