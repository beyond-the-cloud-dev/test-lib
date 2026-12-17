---
name: test-lib-data
description: Test data in Apex with Test Lib (TestModule.cls), one <Object>TestModule class per object with a Builder for records that are inserted and a Mocker for records that exist only in memory. Use when creating test records, a test data factory or @TestSetup data, when a test needs fake Ids, formula or system fields, parent fields or child records without DML, or when adding or changing an AccountTestModule-style class, in a project that contains TestModule.cls or uses the btcdev package.
---

# Test Lib: Test Data

Each object has one `<Object>TestModule` class with two entry points:

| | `Builder()` | `Mocker()` |
|---|---|---|
| Makes | A record you can insert | A record in memory only |
| Save | `buildAndInsert()` | Never |
| Formula, `CreatedDate`, parent and child fields | No | Yes |
| Use it when | Triggers, SOQL or sharing are part of the test | The code only reads the records it gets |

Prefer `Mocker()`. It is faster, and the test doesn't break when someone adds a validation rule.

## Rules

1. Look for an existing `<Object>TestModule` first and add to it. Never create a second one or another `TestDataFactory`.
2. Keep valid default values in the module, so that `Builder().buildAndInsert()` works without arguments. In the test, set only the fields the test is about.
3. Give every method that a test calls in the middle of a chain the type of the inner class (`Builder` or `Mocker`), and end it with `return this;`.
4. Cast the result: `(Account) AccountTestModule.Builder().build()`, `(List<Account>) AccountTestModule.Builder().build(5)`.
5. For many records call `buildAndInsert(200)`. Don't call `buildAndInsert()` in a loop.
6. If Test Lib is installed as the `btcdev` package, write `btcdev.TestModule`.

## The module

```apex
@IsTest
public class CaseTestModule implements TestModule.BuilderProvider, TestModule.MockerProvider {
    public static Builder Builder() {
        return new Builder();
    }

    public static Mocker Mocker() {
        return new Mocker();
    }

    public class Builder extends TestModule.RecordBuilder {
        private Builder() {
            super(new Templates());
        }

        public Builder escalated() {
            super.useTemplate('escalated');
            return this;
        }

        public Builder withSubject(String subject) {
            super.set(Case.Subject, subject);
            return this;
        }

        public Builder withAccount(Id accountId) {
            super.set(Case.AccountId, accountId);
            return this;
        }
    }

    public class Mocker extends TestModule.RecordMocker {
        private Mocker() {
            super(new Templates());
        }

        public Mocker withFakeId() {
            super.setFakeId();
            return this;
        }

        public Mocker withPriority(String priority) {
            super.set(Case.Priority, priority);
            return this;
        }

        public Mocker withAccountName(String accountName) {
            super.set('Account.Name', accountName);
            return this;
        }

        public Mocker createdOn(Datetime createdDate) {
            super.set('CreatedDate', createdDate);
            return this;
        }
    }

    public class Templates implements TestModule.Template {
        public SObject defaultTemplate() {
            return new Case(Subject = 'Test Case', Status = 'New', Origin = 'Web', Priority = 'Medium');
        }

        public Map<String, SObject> templates() {
            return new Map<String, SObject>{ 'escalated' => new Case(Subject = 'Escalated Case', Priority = 'High', IsEscalated = true) };
        }
    }
}
```

- Use field tokens (`Case.Subject`) for normal fields, and text for what tokens can't reach: parent fields (`'Account.Name'`, `'Account.Parent.Name'`), formulas and system fields.
- `useTemplate` is available on the Builder. It writes the template's fields over the current ones.
- The Mocker builds records through JSON, so it can fill fields that Apex can't write.

## In a test

```apex
@IsTest
private class CaseTestModuleUsageTest {
    @IsTest
    static void insertsCasesForAccount() {
        Account customer = new Account(Name = 'Acme');
        insert customer;

        List<Case> cases = (List<Case>) CaseTestModule.Builder().escalated().withAccount(customer.Id).buildAndInsert(3);

        Assert.areEqual(3, [SELECT COUNT() FROM Case WHERE AccountId = :customer.Id AND Priority = 'High'], 'Three cases should be saved.');
        Assert.isNotNull(cases[0].Id, 'Inserted records should have an Id.');
    }

    @IsTest
    static void mocksCaseWithReadOnlyFields() {
        Case oldCase = (Case) CaseTestModule.Mocker()
            .withFakeId()
            .withAccountName('Acme')
            .createdOn(Datetime.now().addDays(-10))
            .build();

        Assert.areEqual('Acme', oldCase.Account.Name, 'Parent fields should be readable.');
        Assert.isTrue(oldCase.CreatedDate < Datetime.now().addDays(-9), 'CreatedDate should be set.');
    }
}
```

Child records: `AccountTestModule.Mocker().setChildren('Contacts', contacts)`, with the child relationship name. Put `setChildren`, `set` and other methods of the library last in the chain, or wrap them in a method of your module, because they return the base type and your own methods are no longer available after them.

## Different values per record

```apex
List<Account> accounts = (List<Account>) AccountTestModule.Builder()
    .withRandomizer(Account.Industry, TestModule.ListRandomizer(new List<String>{ 'Technology', 'Finance' }))
    .build(4);
```

- Despite the name, the values are not random. They follow the index of the record, so the test gives the same result every time.
- For values from code, implement `TestModule.FieldRandomizer` with `Object generate(Integer index)`. Use it for unique fields, such as `'user' + index + '@example.com'`.
- `TestModule.RecordRandomizer` sets several fields at once.
- A randomizer always wins over `set(...)` and templates, whatever the order.

## Utilities

- `TestModule.fakeId(Account.SObjectType)` returns a new valid Id each time. Use it for records you create with `new` and for Ids passed to the code under test. Never write Ids by hand.
- `withRecordType('Partner')` takes the developer name of the record type. The object must have record types, or it throws `Invalid field RecordTypeId`.

## Common mistakes

| Mistake | Fix |
|---|---|
| `Builder().set(Account.Name, 'A').withIndustry('Energy')` doesn't compile | `set` returns the base type. Call your own methods first, or add a method to the module |
| A template overwrites the value set before it | Apply the template first, then the single fields |
| Setting `CreatedDate` or a formula on a `Builder()` | Use `Mocker()` |
| Inserting a record from `Mocker()` | Use `Builder().buildAndInsert()` |
| Checking user permissions on the insert itself | `buildAndInsert` saves in system mode. Use it for data, and test permissions on your own code |
| Copying default values into every test | Move them to `defaultTemplate()` |
