// @vitest-environment jsdom
import {expect,it} from "vitest";
import {targetAt} from "../src/selection.ts";
it("prefers the solid linked to a label and ignores hidden or unrelated pixels",()=>{
  const root=document.createElement("div");
  root.innerHTML='<div data-anchor="fig"><div class="oui3-label" data-anchor="tag"><span class="oui3-label-tag">Rotor</span></div></div>';
  for(const node of root.querySelectorAll("*")) node.getBoundingClientRect=()=>new DOMRect(20,20,70,20);
  const pick=()=>targetAt(root,'tag = Label(rotor, "Rotor")',{x:10,y:10},{x:100,y:50});
  expect(pick()?.id).toBe("rotor");
  root.querySelector("div")!.hidden=true;
  expect(pick()).toBeUndefined();
});
