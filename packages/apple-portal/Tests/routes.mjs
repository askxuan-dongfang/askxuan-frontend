// Read the actual React/Vue route declarations. No copied whitelist in the app.
import ts from '../../../apps/web-h5/node_modules/typescript/lib/typescript.js'
import { readFileSync } from 'node:fs'
import { posix as path } from 'node:path'
import assert from 'node:assert/strict'

function parse(file) {
  const src = readFileSync(new URL('../../../' + file, import.meta.url),'utf8')
  return ts.createSourceFile(file, src, ts.ScriptTarget.Latest, true)
}
function array(file, name) {
  for (const statement of parse(file).statements) {
    if (!ts.isVariableStatement(statement)) continue
    const decl = statement.declarationList.declarations.find(d => d.name.getText() === name)
    if (!decl) continue
    const value = decl.initializer
    const init = ts.isSatisfiesExpression(value) ? value.expression : value
    assert(ts.isArrayLiteralExpression(init), name)
    return init.elements
  }
  throw Error('Missing array ' + name)
}

const index = {customer:[], master:[], platform:[], temple:[]}
function react(node, parent = '/') {
  if (ts.isJsxSelfClosingElement(node) || ts.isJsxElement(node)) {
    const tag = node.openingElement ?? node
    if (tag.tagName.getText() === 'Route') {
      const prop = tag.attributes.properties.find(p => p.name?.getText() === 'path')
      if (prop) {
        assert(ts.isStringLiteral(prop.initializer))
        parent = path.resolve(parent, prop.initializer.text)
        if (parent === '/*') return
        if (parent !== '/') index[/^\/m(\/|$)/.test(parent) ? 'master' : 'customer'].push(parent)
      }
    }
  }
  ts.forEachChild(node, child => { react(child,parent) })
}
react(parse('apps/web-h5/src/App.tsx'))

const admin = 'apps/web-platform-admin/src/'
const field = (node, name) => node.properties.find(p => p.name?.getText() === name)?.initializer
function vue(role, parent, nodes) {
  for (const node of nodes) {
    if (ts.isSpreadElement(node)) {
      const name = node.expression.getText()
      if (name === 'commerceRoutes') vue(role,parent,array(admin+'commerce/routes.ts',name))
      else if (name.startsWith('agentCenterSections.map')) {
        for (const section of array('packages/admin-ui/workspaces.ts','agentCenterSections')) {
          index[role].push('/admin'+field(section,'path').text)
        }
      } else throw Error('Unknown route spread ' + name)
      continue
    }
    const part = field(node,'path')
    assert(ts.isStringLiteral(part))
    if (part.text.includes('pathMatch')) continue
    const current = path.join(parent,part.text).replace(/\/$/,'')
    index[role].push(current)
    const children = field(node,'children')
    if (children) vue(role,current,children.elements ?? array(admin+'router/agentCenter.ts',children.getText()))
  }
}
vue('platform','/admin',array(admin+'router/index.ts','routes'))
vue('temple','/temple',array('apps/web-temple-admin/src/router/index.ts','routes'))
for (const [role, paths] of Object.entries(index)) {
  index[role] = [...new Set(paths)].sort()
  assert(index[role].length > 0)
  console.error(role,index[role].length)
}
console.log(JSON.stringify(index,null,2))
