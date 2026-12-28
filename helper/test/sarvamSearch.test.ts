import { expect, it, vi } from "vitest";
import { sarvamSearch, SearchSetupRequired } from "../src/search/sarvam.ts";

const request = { kind:"web", query:"rain in Mumbai", freshness:"day" } as const;
const signal = new AbortController().signal;
const options = { key:"test-only", agent:"agent_1" };
function stream(finishReason:string, toolName = "web_search") {
  const urls = ["https://news.example.com/rain","https://localhost/private","https://unverified.example.com/other"];
  const events = [
    {type:"tool-input-available",toolCallId:"tool1",toolName},
    {type:"tool-output-available",toolCallId:"tool1",output:urls.slice(0,2).map(url=>({url}))},
    {type:"text-delta",delta:JSON.stringify({results:urls.map(url=>({title:"Rain",text:"बारिश",url}))})},
    {type:"finish",finishReason},
  ];
  const bytes = new TextEncoder().encode(events.map(e=>"data: "+JSON.stringify(e)+"\r\n\r\n").join(""));
  return new Response(new ReadableStream({start(controller) {
    for (let i = 0; i < bytes.length; i += 11) controller.enqueue(bytes.slice(i,i+11));
    controller.close();
  }}));
}
it("uses an isolated Sarvam session and accepts only links returned by web search",async()=>{
  const fetch = vi.fn<typeof globalThis.fetch>().mockResolvedValueOnce(Response.json({id:"session-1"})).mockResolvedValueOnce(stream("stop"));
  const results = await sarvamSearch({...options,fetch}).search(request,signal);
  expect(results).toEqual([{url:"https://news.example.com/rain",source:"news.example.com",text:"बारिश",forAI:"बारिश",title:"Rain"}]);
  expect(fetch.mock.calls.map(c=>c[0])).toEqual(["https://chat.sarvamclaw.sarvam.ai/v1/conversations","https://chat.sarvamclaw.sarvam.ai/v1/responses"]);
  for (const [,opts] of fetch.mock.calls) {
    expect(opts?.headers).toMatchObject({"X-Panja-Origin":"managed_agents",Authorization:"Bearer test-only"});
    expect(opts?.redirect).toBe("error");
    expect(opts?.body).not.toContain("test-only");
  }
});
it("requires both a key and a configured agent before making a request",async()=>{
  const fetch = vi.fn<typeof globalThis.fetch>();
  await expect(sarvamSearch({fetch}).search(request,signal)).rejects.toMatchObject({problem:"missing_key"});
  await expect(sarvamSearch({key:"test-only",fetch}).search(request,signal)).rejects.toThrow(SearchSetupRequired);
  await expect(sarvamSearch({...options,fetch}).search(request,AbortSignal.abort())).rejects.toBeDefined();
  expect(fetch).not.toHaveBeenCalled();
});
it.each([["length","web_search"],["stop","unrelated"]])("rejects incomplete and unrelated events",async(reason,name)=>{
  const fetch = vi.fn<typeof globalThis.fetch>().mockResolvedValueOnce(Response.json({id:"session-1"})).mockResolvedValueOnce(stream(reason,name));
  await expect(sarvamSearch({...options,fetch}).search(request,signal)).rejects.toMatchObject({problem:"unavailable"});
});
