// Runs highlight.js and flattens its token tree into something cheap to bridge:
//   scopes: unique scope stacks, outermost first, space separated ("meta string")
//   runs:   [scopeIndex, utf16Start, utf16Length, ...] for every scoped piece of text
// Unscoped text is left out; the caller already has the source string.
function __tokenize(code, language) {
  var result = hljs.highlight(code, { language: language, ignoreIllegals: true });
  var scopes = [], index = {}, runs = [], pos = 0;

  function walk(node, stack) {
    if (typeof node === 'string') {
      if (stack && node.length) {
        var i = index[stack];
        if (i === undefined) { i = index[stack] = scopes.length; scopes.push(stack); }
        var n = runs.length;
        if (n && runs[n - 3] === i && runs[n - 2] + runs[n - 1] === pos) runs[n - 1] += node.length;
        else runs.push(i, pos, node.length);
      }
      pos += node.length;
      return;
    }
    var scope = node.scope;
    // "language:xyz" only marks an embedded sub-language; it carries no style.
    var next = (scope && scope.indexOf('language:') !== 0) ? (stack ? stack + ' ' + scope : scope) : stack;
    for (var c = 0; c < node.children.length; c++) walk(node.children[c], next);
  }

  walk(result._emitter.rootNode, '');
  return { scopes: scopes, runs: runs, length: pos };
}

function __hasLanguage(name) { return !!hljs.getLanguage(name); }

// .gitignore and its relatives: nothing in highlight.js fits, and the syntax is two rules.
hljs.registerLanguage('ignore', function (hljs) {
  return {
    name: 'Ignore file',
    contains: [hljs.COMMENT(/^\s*#/, /$/), { scope: 'keyword', match: /^!/ }]
  };
});
