/** Create an element with a class, optional text, and put it inside `parent`. */
export function el<K extends keyof HTMLElementTagNameMap>(tag: K, cls: string, parent?: Element, content?: string): HTMLElementTagNameMap[K] {
  const e = document.createElement(tag);
  e.className = cls;
  if (content !== undefined) e.textContent = content;
  parent?.append(e);
  return e;
}

export function control(parent:HTMLElement,label:string,action:()=>void) {
  const button=el("button","study-action",parent,label);
  button.type="button";
  button.onclick=action;
  return button;
}
