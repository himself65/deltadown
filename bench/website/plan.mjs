// A long answer as an assistant writes it: the plan for a small café. The café, its neighbors and
// all prices are made up. The numbers in the text come from the tables, so that they agree.

const words = {
  en: {
    money: (n) => `${n < 0 ? '-' : ''}$${Math.abs(Math.round(n)).toLocaleString('en')}`,
    price: 6.4, rent: 3800, staff: 6400, other: 1900, build: 46_000, deposit: 11_400, before: 7600, scale: 1,
    first: ['Copper', 'Morning', 'North', 'Paper', 'Little', 'Harbor', 'Maple', 'Second', 'Quiet', 'Blue'],
    last: ['Cup', 'Lane Coffee', 'Roasters', 'Street Café'],
    kinds: ['Takeaway', 'Roaster', 'Bakery and coffee', 'Chain', 'Brunch'],
    notes: ['Busy before 9, empty after 2', 'Good beans, slow service', 'Many laptops, few seats', 'Cheap, no milk choices', 'Queue on weekends'],
    equipment: ['Espresso machine, two groups|1|7800', 'Espresso grinder|2|1150', 'Filter grinder|1|900', 'Batch brewer|1|650', 'Water filter|1|420', 'Kettle with temperature control|2|140', 'Scales|3|60', 'Milk pitchers|8|18', 'Tampers and mats|2|75', 'Knock box|2|45', 'Under-counter fridge|2|980', 'Display fridge for cakes|1|2100', 'Freezer|1|760', 'Ice machine|1|1450', 'Dishwasher|1|2300', 'Sink, three basins|1|540', 'Work tables, steel|2|320', 'Shelves|6|85', 'Oven for pastry|1|1250', 'Blender|1|380', 'Cash register and card reader|1|890', 'Tablet for orders|1|350', 'Receipt printer|1|210', 'Music system|1|430', 'Tables|9|160', 'Chairs|22|65', 'Bar stools|5|80', 'Outdoor bench|2|240', 'Lamps|10|70', 'Menu board|1|180', 'Cups and saucers|80|6', 'Glasses|60|3', 'Plates|50|5', 'Cutlery sets|60|4', 'Trays|12|9', 'Bins|4|55', 'First aid box|1|40', 'Fire extinguisher|2|65', 'Cleaning set|1|120', 'Uniforms|6|35'],
    tasks: ['Choose the space and check what the lease allows', 'Ask the city which permits you need', 'Register the business', 'Open a business account', 'Sign the lease', 'Get three offers for the building work', 'Order the espresso machine', 'Draw the floor plan', 'Apply for the food permit', 'Check water pressure and power', 'Start the building work', 'Taste coffee from five roasters', 'Agree on prices with the roaster', 'Find a bakery for pastry', 'Choose the milk supplier', 'Design the menu', 'Design the sign', 'Order furniture', 'Write the job offers', 'Meet the first applicants', 'Hire two baristas', 'Install the machines', 'Set up the card reader', 'Pass the health inspection', 'Train the team for one week', 'Write down every recipe', 'Test the menu with friends', 'Fix what was slow', 'Take photos for the website', 'Invite the neighbors', 'Open for three quiet days', 'Correct prices and portions', 'Open the doors', 'Look at the numbers every Sunday'],
  },
  zh: {
    money: (n) => `${n < 0 ? '-' : ''}${Math.abs(Math.round(n)).toLocaleString('en')} 元`,
    price: 26, rent: 15_000, staff: 21_000, other: 6500, build: 180_000, deposit: 45_000, before: 28_000, scale: 4,
    first: ['半山', '青禾', '小满', '南枝', '拾光', '白盐', '山月', '木子', '归鸟', '云边'],
    last: ['咖啡', '咖啡馆', '烘焙', '手冲'],
    kinds: ['外带小店', '自家烘焙', '面包加咖啡', '连锁', '早午餐'],
    notes: ['早上 9 点前很忙，下午没人', '豆子好，出杯慢', '带电脑的人多，座位少', '便宜，不能换奶', '周末要排队'],
    equipment: ['双头意式咖啡机|1|28000', '意式磨豆机|2|4500', '手冲磨豆机|1|3600', '美式滴滤机|1|2600', '净水器|1|1800', '控温手冲壶|2|560', '电子秤|3|180', '拉花缸|8|60', '压粉锤和垫|2|240', '敲渣桶|2|150', '台下冷藏柜|2|3200', '蛋糕展示柜|1|6800', '冷冻柜|1|2400', '制冰机|1|4600', '洗碗机|1|7200', '三槽水池|1|1600', '不锈钢操作台|2|980', '置物架|6|260', '小烤箱|1|3900', '冰沙机|1|1200', '收银机和扫码枪|1|2800', '点单平板|1|1500', '小票打印机|1|600', '音响|1|1300', '桌子|9|480', '椅子|22|220', '吧台凳|5|260', '户外长凳|2|750', '灯具|10|210', '菜单牌|1|500', '咖啡杯和碟|80|22', '玻璃杯|60|10', '盘子|50|16', '餐具|60|12', '托盘|12|28', '垃圾桶|4|160', '急救箱|1|120', '灭火器|2|180', '清洁工具|1|350', '工作服|6|110'],
    tasks: ['选好铺面，确认能不能做餐饮', '问清楚要办哪些证', '注册营业执照', '开对公账户', '签租约', '找三家装修公司报价', '订咖啡机', '画平面图', '办食品经营许可证', '检查水压和电路', '开始装修', '试五家烘焙商的豆子', '和烘焙商谈好价格', '找一家面包房供货', '定牛奶供应商', '设计菜单', '设计招牌', '订桌椅', '发招聘信息', '面试', '招两名咖啡师', '安装设备', '开通收款', '通过消防和卫生检查', '全员培训一周', '写下每款饮品的配方', '请朋友来试菜单', '改掉出杯慢的环节', '拍照，上线点评页面', '请附近的邻居来坐坐', '试营业三天', '调整价格和分量', '正式开业', '每周日看一次账'],
  },
};

const table = (head, align, rows) => [head, align, ...rows].map((cells) => `| ${cells.join(' | ')} |`).join('\n');

function numbers(w) {
  const equipment = w.equipment.map((line) => {
    const [name, count, price] = line.split('|');
    return { name, count: Number(count), price: Number(price), sum: count * price };
  });
  const machines = equipment.reduce((all, { sum }) => all + sum, 0);
  let cash = 0;
  const months = Array.from({ length: 36 }, (_, i) => {
    const season = [0.95, 0.96, 1, 1.02, 1.04, 1.03, 0.98, 0.97, 1.02, 1.05, 1.04, 0.99][i % 12];
    const cups = Math.round((52 + 58 * (1 - Math.exp(-i / 6))) * season);
    const sales = cups * 30 * w.price;
    const goods = sales * 0.31;
    const fixed = w.rent + w.staff + w.other;
    const profit = sales - goods - fixed;
    cash += profit;
    return { month: i + 1, cups, sales, goods, fixed, profit, cash };
  });
  const low = Math.min(...months.map((month) => month.cash));
  const reserve = Math.ceil((-low * 1.5) / 1000) * 1000;
  const total = w.build + machines + w.deposit + w.before + reserve;
  const even = months.find((month) => month.profit > 0);
  const back = months.find((month) => month.cash >= total);
  const need = Math.ceil((w.rent + w.staff + w.other) / (w.price * 0.69 * 30));
  return { equipment, machines, months, reserve, total, even, back, need };
}

/** The whole plan as Markdown. */
export function plan(locale) {
  const w = words[locale];
  const { money } = w;
  const n = numbers(w);
  const cafes = Array.from({ length: 40 }, (_, i) => [
    i + 1,
    `${w.first[(i * 7) % 10]}${locale === 'en' ? ' ' : ''}${w.last[(i + Math.floor(i / 10)) % 4]}`,
    w.kinds[(i * 3) % 5],
    locale === 'en' ? `${2 + ((i * 5) % 14)} min` : `${2 + ((i * 5) % 14)} 分钟`,
    locale === 'en' ? `$${(3.8 + ((i * 7) % 12) / 5).toFixed(2)}` : `${16 + ((i * 7) % 18)} 元`,
    (3.6 + ((i * 11) % 13) / 10).toFixed(1),
    w.notes[(i * 2 + (i % 3)) % 5],
  ]);
  const year = (from) => n.months.slice(from, from + 12).reduce((all, month) => all + month.profit, 0);
  const cash = n.months.map((m) => [m.month, m.cups, money(m.sales), money(m.goods), money(m.fixed), money(m.profit), money(m.cash)]);
  const buy = n.equipment.map(({ name, count, price, sum }) => [name, count, money(price), money(sum)]);
  const tasks = w.tasks.map((task, i) => (locale === 'en' ? `- [ ] **Week ${1 + Math.floor(i / 2)}:** ${task}` : `- [ ] **第 ${1 + Math.floor(i / 2)} 周**：${task}`)).join('\n');
  const start = [
    [w.build, 'Building work', '装修'], [n.machines, 'Equipment', '设备'], [w.deposit, 'Deposit, three months', '押金，三个月房租'],
    [w.before, 'Costs before opening', '开业前的开销'], [n.reserve, 'Reserve', '备用金'],
  ].map(([sum, en, zh]) => [locale === 'en' ? en : zh, money(sum), `${Math.round((sum / n.total) * 100)}%`]);

  if (locale === 'en')
    return `# A plan for your café

You need about **${money(n.total)}** to open. If the numbers below hold, the café earns more than it spends from month ${n.even.month}, and ${n.back ? `has paid back the money by month ${n.back.month}` : 'needs more than three years to pay the money back'}. The largest risk is not the coffee. It is the rent, so do not sign a lease before you have read section 4.

## 1. The idea

A small neighborhood café with 22 seats, good filter coffee and a short menu. People come on the way to work, and some stay to read or to talk. There is no kitchen: pastry comes from a bakery each morning.

- **For whom:** people who live or work within ten minutes on foot
- **What they pay:** ${money(w.price)} on average, with a drink and sometimes a pastry
- **Open:** 7:30 to 17:00, closed on Mondays in the first three months
- **What is different:** a quiet room, fast service in the morning, and staff who know your name

> Keep the menu short. Every drink that you add makes the queue slower and the storage fuller.

## 2. Who is already there

I assumed 40 cafés within a quarter of an hour on foot. Visit at least ten of them, once in the morning and once in the afternoon, and correct this table with what you see.

${table(['#', 'Name', 'Kind', 'On foot', 'Flat white', 'Rating', 'Note'], ['---:', '---', '---', '---:', '---:', '---:', '---'], cafes)}

Three things stand out:

1. Most places are busy **before 9** and empty in the afternoon. A second reason to visit, such as good cake or a quiet table, is worth more than a lower price.
2. Many are slow. If you serve a coffee in less than two minutes, people will notice.
3. Few of them roast their own beans. You do not have to either, but say on the menu where yours come from.

## 3. What you sell

| Drink | Price | Cost of goods | Left over |
| --- | ---: | ---: | ---: |
| Espresso | $3.20 | $0.60 | $2.60 |
| Flat white | $4.80 | $1.20 | $3.60 |
| Filter coffee | $4.20 | $0.70 | $3.50 |
| Iced latte | $5.40 | $1.50 | $3.90 |
| Tea | $3.90 | $0.50 | $3.40 |
| Pastry | $4.10 | $2.10 | $2.00 |

Pastry earns little by itself, but it makes people stay and order a second drink. Sell it, and do not expect it to pay the rent.

## 4. The space

Look for 60 to 80 square meters on the side of the street where people walk *to* work. A corner is better than the middle of a block. Before you sign, ask for these in writing:

- that food and drinks are allowed in the building
- who pays for the power line, if the espresso machine needs a stronger one
- how much the rent can rise each year, with a limit
- whether you can hand the lease to somebody else if you stop

A simple rule: the rent should stay below **15%** of sales. At ${money(w.rent)} a month, that means sales of at least ${money(w.rent / 0.15)}.

## 5. What it costs to open

${table(['Item', 'Cost', 'Share'], ['---', '---:', '---:'], [...start, ['**Total**', `**${money(n.total)}**`, '**100%**']])}

The reserve is there for the first months, when you spend more than you earn. Do not use it for a nicer counter.

### Equipment

Buy the espresso machine and the grinders new, with a service contract. Nearly everything else can be second-hand, which can save a third.

${table(['Item', 'Number', 'Price', 'Sum'], ['---', '---:', '---:', '---:'], [...buy, ['**All equipment**', '', '', `**${money(n.machines)}**`]])}

## 6. People

You need two people behind the bar in the morning and one in the afternoon. With you as the third, two baristas are enough for the first year. Pay a little more than the café next door: somebody who leaves after two months costs you more than the difference.

| Role | Hours a week | When |
| --- | ---: | --- |
| You | 45 | Mornings, orders, books |
| Barista | 36 | Tuesday to Saturday |
| Barista | 28 | Mornings and Sunday |

## 7. The first three years, month by month

I start with ${n.months[0].cups} cups a day and let it grow to about ${n.months[35].cups}. Goods cost 31% of sales. Rent, wages and other fixed costs stay the same, which is a simplification: plan for a rise each year.

${table(['Month', 'Cups a day', 'Sales', 'Goods', 'Fixed costs', 'Profit', 'Profit so far'], Array(7).fill('---:'), cash)}

To cover its costs, the café must sell **${n.need} cups a day**. The profit is ${money(year(0))} in the first year, ${money(year(12))} in the second and ${money(year(24))} in the third, before tax and before you pay yourself.

## 8. What can go wrong

- **Fewer guests than planned.** With 20% fewer cups, the first year ends with a clear loss. Decide now at which number you would change something.
- **The building work takes longer.** Add six weeks to whatever the builder says, and do not promise an opening day before the inspection.
- **You get ill.** Teach one barista to open, close and order without you, in the first month.
- **A chain opens next door.** You cannot win on price. You can win on taste, on calm and on knowing people.

## 9. What to do, week by week

${tasks}

## 10. What I would do next

Start with the space, because everything else depends on it. This week, walk through two neighborhoods at 8 in the morning and count the people who pass in ten minutes. Then send me the rent, the size and that number, and I will calculate the plan again for each address.
`;

  return `# 你的咖啡馆开店计划

开这家店大约要准备 **${money(n.total)}**。按下面的估算，第 ${n.even.month} 个月开始每月有盈余，${n.back ? `第 ${n.back.month} 个月收回全部投入` : '三年内还收不回全部投入'}。最大的风险不是咖啡做得好不好，而是房租，所以看完第 4 节再签合同。

## 1. 开一家什么样的店

一家有 22 个座位的社区咖啡馆，手冲做得好，菜单很短。早上大家上班路上来买一杯，下午有人来看书、聊天。店里不设厨房，面包每天早上由面包房送来。

- **客人是谁**：步行 10 分钟以内的住户和上班族
- **客单价**：平均 ${money(w.price)}，一杯饮品，偶尔加一块面包
- **营业时间**：7:30 到 17:00，前三个月周一休息
- **和别家有什么不同**：安静，早上出杯快，店员记得住熟客

> 菜单一定要短。每多一款饮品，排队就更慢，库存也更满。

## 2. 附近有哪些店

我先假设步行一刻钟之内有 40 家咖啡店。建议你至少去其中 10 家，早上和下午各去一次，再用看到的情况修正这张表。

${table(['#', '店名', '类型', '步行', '拿铁', '评分', '观察'], ['---:', '---', '---', '---:', '---:', '---:', '---'], cafes)}

有三点很明显：

1. 大多数店**早上 9 点前**很忙，下午却空着。与其降价，不如给客人第二个来的理由，比如好吃的蛋糕，或者一张安静的桌子。
2. 出杯普遍偏慢。如果你能在两分钟内出一杯，客人会记住。
3. 自己烘豆子的店不多。你也不必自己烘，但要在菜单上写清楚豆子从哪里来。

## 3. 卖什么

| 饮品 | 售价 | 原料成本 | 毛利 |
| --- | ---: | ---: | ---: |
| 浓缩 | 16 元 | 3 元 | 13 元 |
| 拿铁 | 26 元 | 7 元 | 19 元 |
| 手冲 | 32 元 | 8 元 | 24 元 |
| 冰拿铁 | 28 元 | 8 元 | 20 元 |
| 茶 | 20 元 | 3 元 | 17 元 |
| 面包 | 18 元 | 9 元 | 9 元 |

面包本身赚得不多，但它能让客人多坐一会儿，再点一杯。可以卖，别指望靠它付房租。

## 4. 怎么选铺面

找 60 到 80 平米的铺面，最好在大家*走去上班*的那一侧，街角比街中间好。签合同前，把这几件事写进合同：

- 这栋楼允许做餐饮
- 咖啡机需要增容时，电费改造由谁出
- 房租每年最多涨多少
- 做不下去时，能不能转租

一个简单的标准：房租不要超过营业额的 **15%**。按每月 ${money(w.rent)} 算，每月至少要卖到 ${money(w.rent / 0.15)}。

## 5. 开店要花多少钱

${table(['项目', '费用', '占比'], ['---', '---:', '---:'], [...start, ['**合计**', `**${money(n.total)}**`, '**100%**']])}

备用金是留给头几个月的，那时候花的比赚的多。别拿它去换更好看的吧台。

### 设备清单

咖啡机和磨豆机买新的，并且签好保养。其他东西基本都可以买二手，大约能省三分之一。

${table(['设备', '数量', '单价', '小计'], ['---', '---:', '---:', '---:'], [...buy, ['**设备合计**', '', '', `**${money(n.machines)}**`]])}

## 6. 需要几个人

早上吧台要两个人，下午一个人就够。算上你自己，第一年再招两名咖啡师。工资比隔壁店高一点：一个人干两个月就走，造成的损失比这点差价大。

| 岗位 | 每周小时 | 时间 |
| --- | ---: | --- |
| 你 | 45 | 早班、订货、记账 |
| 咖啡师 | 36 | 周二到周六 |
| 咖啡师 | 28 | 早班和周日 |

## 7. 头三年，每个月的账

从每天 ${n.months[0].cups} 杯开始，慢慢涨到 ${n.months[35].cups} 杯左右。原料占营业额的 31%。房租、工资和其他固定开销按不变计算，这是简化的算法，实际每年都要留出上涨的空间。

${table(['月份', '每天杯数', '营业额', '原料', '固定开销', '当月利润', '累计利润'], Array(7).fill('---:'), cash)}

每天卖出 **${n.need} 杯**才能打平。第一年的利润是 ${money(year(0))}，第二年 ${money(year(12))}，第三年 ${money(year(24))}，都还没有扣税，也没有算你自己的工资。

## 8. 可能会出什么问题

- **客人比预想的少。** 如果少两成，第一年会明显亏损。现在就想好，跌到什么数字就要调整。
- **装修拖期。** 在装修公司说的时间上再加六周，检查通过之前不要公布开业日期。
- **你生病了。** 第一个月就教会一名咖啡师独自开店、关店和订货。
- **隔壁开了连锁店。** 拼价格赢不了，能赢的是味道、安静，还有和熟客的关系。

## 9. 每周要做的事

${tasks}

## 10. 接下来先做什么

先找铺面，因为其他事都取决于它。这周挑两个街区，早上 8 点去站十分钟，数一数有多少人经过。然后把房租、面积和这个人数发给我，我按每个地址重新算一遍。
`;
}
