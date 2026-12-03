const fs = require('node:fs');
const path = require('node:path');

const root = fs.realpathSync.native(path.resolve(__dirname, '..'));
const mapFile = 'codemap.md';
const read = file => fs.readFileSync(path.join(root, file), 'utf8').replace(/\r\n/g, '\n');
const map = read(mapFile);
const sections = map.split(/^## /m).slice(1).map(section => {
  const [title, ...lines] = section.split('\n');
  return { title: title.trim(), body: lines.join('\n').trim() };
});

function checkLinks() {
  const errors = [];
  const checked = new Set();
  if (!sections.length) errors.push('代码地图缺少可以查询的二级标题');
  for (const file of ['AGENTS.md', 'README.md', mapFile]) {
    const links = new Set();
    const lines = (file === mapFile ? map : read(file)).split('\n');
    lines.forEach((line, index) => {
      for (const match of line.matchAll(/\[[^\]]*\]\((?:<([^>]+)>|([^\s)]+))(?:\s+"[^"]*")?\)/g)) {
        const target = (match[1] ?? match[2]).split('#')[0];
        if (!target || /^(?:[a-z][a-z0-9+.-]*:|\/\/)/i.test(target)) continue;
        const absolute = path.resolve(root, target);
        const relative = path.relative(root, absolute);
        if (path.isAbsolute(target) || path.isAbsolute(relative) || relative.split(path.sep)[0] === '..') {
          errors.push(`${file}:${index + 1} 请使用仓库内的相对路径 ${target}`);
          continue;
        }
        links.add(relative);
        if (checked.has(absolute)) continue;
        if (!fs.existsSync(absolute) || fs.realpathSync.native(absolute) !== absolute) {
          errors.push(`${file}:${index + 1} 找不到大小写一致的路径 ${target}`);
        } else {
          checked.add(absolute);
        }
      }
    });
    if (file !== mapFile && !links.has(mapFile)) errors.push(`${file} 缺少指向 ${mapFile} 的入口`);
  }
  if (errors.length) {
    console.error(errors.join('\n'));
    process.exitCode = 1;
  } else {
    console.log(`已检查 ${sections.length} 个章节和 ${checked.size} 个本地链接目标。`);
  }
}

function showSections(query) {
  if (!query) {
    console.log(sections.map(section => section.title).join('\n'));
    return;
  }
  const term = query.toLowerCase();
  const titled = sections.filter(section => section.title.toLowerCase().includes(term));
  const matches = titled.length ? titled : sections.filter(section => section.body.toLowerCase().includes(term));
  if (!matches.length) {
    console.error(`找不到“${query}”。运行 node tools/codemap.cjs 查看章节。`);
    process.exitCode = 1;
    return;
  }
  console.log(matches.map(section => `## ${section.title}\n\n${section.body}`).join('\n\n'));
}

const query = process.argv.slice(2).join(' ').trim();
if (query === '--check') checkLinks();
else showSections(query);
