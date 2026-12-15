import { createMarkdownRenderer } from 'vitepress';

// Both versions of every example were compiled and tested in a scratch org.
// Do the same when you change them.
const examples = [
    {
        library: 'Test Lib',
        repo: 'test-lib',
        prompt: 'I need an account that is ten days old and has a parent.',
        before: `Account parent = new Account(Name = 'Globex');
insert parent;

Account customer = new Account(
    Name = 'Acme',
    ParentId = parent.Id
);
insert customer;

Test.setCreatedDate(customer.Id, Datetime.now().addDays(-10));

customer = [
    SELECT Id, Name, CreatedDate, Parent.Name
    FROM Account
    WHERE Id = :customer.Id
];`,
        after: `// No insert, no query
Account customer = (Account) AccountTestModule.Mocker()
    .setFakeId()
    .set('CreatedDate', Datetime.now().addDays(-10))
    .set('Parent.Name', 'Globex')
    .build();`
    }
];

export default {
    async load() {
        const md = await createMarkdownRenderer(process.cwd());
        const highlight = code => md.render('```apex:no-line-numbers\n' + code + '\n```');

        return {
            title: 'Your AI agent can write Test Lib code',
            intro: 'Add the free skill, and Claude Code, Cursor, Codex or GitHub Copilot knows the library.',
            examples: examples.map(example => ({
                ...example,
                before: highlight(example.before),
                after: highlight(example.after)
            }))
        };
    }
};
