import type {AgentConfig, AgentWorkspace, InputField} from '@/api/agentOperations'

export function pendingSections(form:AgentConfig,saved:AgentConfig){
  const sections:{label:string;keys:(keyof AgentConfig)[]}[]=[
    {label:'人设与模型',keys:['name','instruction','model','maxOutputTokens']},
    {label:'对话策略',keys:['conversationPolicy']},
    {label:'知识与记忆',keys:['knowledgeEnabled','memoryEnabled','webSearchEnabled','knowledgeBaseIds','retrieval']},
    {label:'技能与工具',keys:['skills','platformCapabilities']},
    {label:'专题报告',keys:['topics']},
    {label:'安全与内容限制',keys:['blockedTerms']},
    {label:'评测用例',keys:['evaluation']},
  ]
  return sections.filter(section=>section.keys.some(key=>JSON.stringify(form[key])!==JSON.stringify(saved[key]))).map(section=>section.label)
}
export function topicInputs(w:AgentWorkspace,config:AgentConfig,code:string):InputField[]{
  const topic=w.topicCatalog?.find(item=>item.code===code)
  const policy=config.topics?.find(item=>item.code===code)
  const items=new Map<string,InputField>()
  const extra=policy?.toolCodes?.filter(tool=>!topic?.requiredToolCodes.includes(tool))??[]
  for(const id of [code,...extra]){
    const skill=w.catalog.find(item=>item.code===id)
    for(const field of skill?.inputSchema.fields??[]){
      if(items.has(field.key))continue
      items.set(field.key,{...field,required:(id===code&&field.required)||!!policy?.requiredFields.includes(field.key),requiredWhen:id===code?field.requiredWhen:undefined})
    }
  }
  for(const field of policy?.additionalFields??[])items.set(field.key,{...field,type:'text'})
  return [...items.values()]
}
export const feedbackLabels:Record<string,string>={incorrect:'计算或事实有误',citation:'引用有问题',irrelevant:'没有回答问题',unclear:'解释不清楚',safety:'内容不合适',other:'其他问题'}
