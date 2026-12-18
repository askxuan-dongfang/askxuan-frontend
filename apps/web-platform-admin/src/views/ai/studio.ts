import type {AgentConfig, AgentWorkspace, InputField} from '@/api/agentOperations'

export const settingTabs = [
  ['/ai/connections/models','模型库'],['/ai/connections/search','联网搜索'],['/ai/connections/quota','问答额度与积分'],
  ['/ai/safety','安全与内容限制'],['/ai/releases','配置历史'],['/ai/connections/legacy','连接与运行参数'],
]
export const studioTabs = [
  ['/ai/agent','人设与模型'],['/ai/dialogue','对话策略'],['/ai/context','知识与记忆'],
]
export const testingTabs = [
  ['/ai/debug','单次试答'],['/ai/evaluations','批量评测'],['/ai/comparison','效果对比'],['/ai/feedback','问题反馈'],
]
export const monitorTabs = [
  ['/ai/runs','对话与工具'],['/ai/errors','异常分析'],['/ai/consumption','用量与成本'],
]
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
