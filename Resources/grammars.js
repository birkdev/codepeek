// Grammars highlight.js does not ship, written for this project. They load after
// highlight.bundle.js and register themselves like any other grammar.

// .gitignore and its relatives: the syntax is two rules.
hljs.registerLanguage('ignore', function (hljs) {
  return {
    name: 'Ignore file',
    contains: [hljs.COMMENT(/^\s*#/, /$/), { scope: 'keyword', match: /^!/ }]
  };
});

// HCL, which is Terraform's language (.tf, .tfvars) and the plain .hcl of Packer, Nomad and others.
hljs.registerLanguage('hcl', function (hljs) {
  var KEYWORDS = {
    keyword: 'for in if else endif endfor',
    literal: 'true false null',
    type: 'string number bool any',
    built_in: 'var local module each self path'
  };
  var NAME = /[A-Za-z_][\w-]*/;
  var NUMBER = { scope: 'number', match: /\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?\b/ };
  var CALL = { scope: 'title.function', match: hljs.regex.concat(/\b/, NAME, /(?=\()/) };
  // ${ … } and %{ … } inside strings hold ordinary expressions.
  var INTERPOLATION = { scope: 'subst', begin: /[$%]\{/, end: /\}/, keywords: KEYWORDS };
  var STRING = { scope: 'string', begin: /"/, end: /"/, contains: [hljs.BACKSLASH_ESCAPE, INTERPOLATION] };
  var HEREDOC = hljs.END_SAME_AS_BEGIN({
    scope: 'string', begin: /<<-?\s*(\w+)\s*$/, end: /^\s*(\w+)\s*$/, contains: [INTERPOLATION]
  });
  INTERPOLATION.contains = [STRING, NUMBER, CALL];
  return {
    name: 'HCL',
    keywords: KEYWORDS,
    contains: [
      hljs.HASH_COMMENT_MODE, hljs.C_LINE_COMMENT_MODE, hljs.C_BLOCK_COMMENT_MODE,
      HEREDOC, STRING, NUMBER,
      // A block opener: a name, any labels, then a brace. resource "aws_instance" "web" {
      { scope: 'keyword', match: hljs.regex.concat(/^\s*/, NAME, /(?=(?:\s+(?:"[^"\n]*"|[A-Za-z_][\w-]*))*\s*\{)/) },
      // An argument: a name followed by a single equals sign.
      { scope: 'attr', match: hljs.regex.concat(/^\s*/, NAME, /(?=\s*=(?!=))/) },
      CALL
    ]
  };
});

// Vue, Svelte and Astro components are HTML with script and style blocks in a
// language named by a lang attribute, plus each framework's own template syntax.
// Everything not carved out below goes to the stock HTML grammar.
function __component(hljs, extra) {
  function block(tag, langs, language) {
    var lang = langs ? '\\b[^>]*\\blang=["\'](?:' + langs + ')["\']' : '\\b';
    return {
      begin: new RegExp('<' + tag + lang + '[^>]*>'), end: new RegExp('</' + tag + '>'),
      subLanguage: language, excludeBegin: true, excludeEnd: true
    };
  }
  return {
    subLanguage: 'xml',
    contains: [
      hljs.COMMENT('<!--', '-->'),
      block('script', 'ts|tsx|typescript', 'typescript'),
      block('script', null, 'javascript'),
      block('style', 'scss|sass', 'scss'),
      block('style', 'less', 'less'),
      block('style', 'stylus|styl', 'stylus'),
      block('style', null, 'css')
    ].concat(extra)
  };
}

hljs.registerLanguage('vue', function (hljs) {
  return __component(hljs, [
    { begin: /\{\{/, end: /\}\}/, subLanguage: 'javascript', excludeBegin: true, excludeEnd: true }
  ]);
});

hljs.registerLanguage('svelte', function (hljs) {
  return __component(hljs, [{
    begin: /\{/, end: /\}/, subLanguage: 'javascript',
    contains: [
      { begin: /\{/, end: /\}/, skip: true },
      // {#if …} {:else} {/each} {@html …}
      { scope: 'keyword', match: /[#:\/@](?:if|else|each|await|then|catch|key|snippet|render|html|const|debug)\b/ }
    ]
  }]);
});

hljs.registerLanguage('astro', function (hljs) {
  return __component(hljs, [
    // The component script between --- fences at the top of the file.
    { begin: /^---\s*$/, end: /^---\s*$/, subLanguage: 'typescript' },
    { begin: /\{/, end: /\}/, subLanguage: 'javascript', contains: [{ begin: /\{/, end: /\}/, skip: true }] }
  ]);
});
