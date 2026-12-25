@IsTest
public class AccountContactRelationTestModule implements TestModule.BuilderProvider {
    public static Builder Builder(Id accountId, Id contactId) {
        return new Builder(accountId, contactId);
    }

    public class Builder extends TestModule.RecordBuilder {
        private Builder(Id accountId, Id contactId) {
            super(new AccountContactRelation(AccountId = accountId, ContactId = contactId));
        }

        public Builder withRoles(String roles) {
            super.set(AccountContactRelation.Roles, roles);
            return this;
        }
    }
}
