static int twice(int n) { return n * 2; }
int main(void) {
    int answer = twice(21);
    answer += 1;
    return answer != 43;
}

// synthetic change
